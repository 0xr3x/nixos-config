#!/usr/bin/env bash
# Bump the pinned version + hash of every package repackaged from a vendor download
# (these aren't in nixpkgs, so `nix flake update` / the flake-update timer never touches them).
#
#   ./bump-versions.sh                 bump packages, then sync the 0xr3x forks with their upstreams
#   ./bump-versions.sh --check         only report what is outdated, change nothing
#   ./bump-versions.sh --packages-only / --forks-only
#   ./bump-versions.sh --yes           don't ask before syncing a fork (checks still run and can still abort)
#
# Forks: before a fork is merged with its upstream, the incoming diff is scanned for red flags (new hosts,
# curl|sh, eval, weakened Electron settings, ...) and, where the fork pins binaries, the pinned hashes are
# re-checked against what the vendor actually serves. You then confirm (or pass --yes). The scan is a heuristic
# aid, not a substitute for reading the diff it prints. Updating flake.lock is left to you (needs sudo):
#   (cd /etc/nixos && sudo nix flake update sidra dbt-fusion) && ./sync-from-system.sh
#
# After a package bump: review `git diff`, then ./apply-to-system.sh && rebuild.
#
# To register a new package, add a function that calls `bump` below. To register a fork, add it to `forks`.
set -euo pipefail
cd "$(dirname "$0")"

check_only=false yes=false do_packages=true do_forks=true
for a in "$@"; do
  case $a in
    --check) check_only=true ;;
    --yes) yes=true ;;
    --packages-only) do_forks=false ;;
    --forks-only) do_packages=false ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

# bump <name> <nix file> <new version> <url> [expected sha256 hex]
bump() {
  local name=$1 file=$2 new=$3 url=$4 expect=${5:-}
  local cur
  cur=$(sed -nE 's/^ *version = "([^"]+)";.*/\1/p' "$file" | head -1)
  if [[ "$cur" == "$new" ]]; then
    echo "✓ $name $cur is up to date"
    return
  fi
  if $check_only; then
    echo "↑ $name $cur → $new available"
    return
  fi
  echo "↑ $name $cur → $new"
  local b32 hex sri
  b32=$(nix-prefetch-url "$url" 2>/dev/null)
  hex=$(nix hash convert --hash-algo sha256 --to base16 "$b32")
  if [[ -n "$expect" && "$hex" != "$expect" ]]; then
    echo "✗ $name: downloaded sha256 $hex does not match the vendor's published $expect — not updating" >&2
    return 1
  fi
  sri=$(nix hash convert --hash-algo sha256 --to sri "$b32")
  sed -i -E "s|^( *version = )\"[^\"]+\";|\1\"$new\";|; s|^( *hash = )\"[^\"]+\";|\1\"$sri\";|" "$file"
  echo "  $file: version=$new hash=$sri"
}

# Claude Desktop: newest .deb in Anthropic's apt index; the index also publishes each package's SHA256.
claude_desktop() {
  local base=https://downloads.claude.ai/claude-desktop/apt/stable
  local idx entry fn ver sum
  idx=$(curl -fsS "$base/dists/stable/main/binary-amd64/Packages")
  fn=$(grep '^Filename:' <<<"$idx" | cut -d' ' -f2 | sort -V | tail -1)
  ver=$(sed -E 's|.*_([^_]+)_amd64\.deb|\1|' <<<"$fn")
  sum=$(awk -v f="$fn" '/^Filename:/{m=($2==f)} m&&/^SHA256:/{print $2; exit}' <<<"$idx")
  bump claude-desktop modules/home/claude-desktop.nix "$ver" "$base/$fn" "$sum"
}

# RStudio: Posit's "latest" URL redirects to the versioned .deb. Posit publishes no checksum for it.
rstudio() {
  local loc ver
  loc=$(curl -fsSI https://rstudio.org/download/latest/stable/desktop/jammy/rstudio-latest-amd64.deb \
    | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}')
  ver=$(sed -E 's|.*/rstudio-(.+)-amd64\.deb|\1|' <<<"$loc")
  [[ -n "$ver" && "$loc" == https://* ]] || { echo "✗ rstudio: could not resolve latest version" >&2; return 1; }
  bump rstudio modules/home/rstudio.nix "$ver" "$loc"
}

# ---- forks -----------------------------------------------------------------------------------------------------

# Forks referenced by this config. The upstream is looked up from GitHub (the fork's parent).
forks=(0xr3x/zen-browser-flake 0xr3x/sidra 0xr3x/dbt-fusion-nix 0xr3x/devc 0xr3x/claude-code-nix)

# Per-fork verifiers: re-check pinned binary hashes in the incoming tree against what the vendor serves.
# Run inside the clone, which is checked out at the fork's HEAD with `upstream/<branch>` fetched. Return non-zero to abort.
verify_dbt_fusion_nix() {
  local ref=$1 sys=x86_64-unknown-linux-gnu comp url ver want got
  for comp in dbt lsp; do
    url=$(git show "$ref:static.json" | jq -r ".$comp.url")
    ver=$(git show "$ref:static.json" | jq -r ".$comp.version")
    want=$(git show "$ref:static.json" | jq -r ".$comp.hashes[\"$sys\"]")
    got=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url "$url-v$ver-$sys.tar.gz" 2>/dev/null)")
    [[ "$got" == "$want" ]] || { echo "  ✗ $comp $ver: pinned $want but CDN serves $got"; return 1; }
    echo "  ✓ $comp $ver hash matches what the dbt CDN serves"
  done
}
# zen-browser-flake: `packages.default` is the official-release `beta` variant (the `twilight` variant is re-hosted on the
# flake author's own GitHub releases, which this config doesn't use). Linux tarballs are hashed unpacked.
verify_zen_browser_flake() {
  local ref=$1 url want got
  url=$(git show "$ref:sources.json" | jq -r '.variants.beta["x86_64-linux"].url')
  want=$(git show "$ref:sources.json" | jq -r '.variants.beta["x86_64-linux"].sha256')
  [[ "$url" == https://github.com/zen-browser/desktop/releases/download/* ]] \
    || { echo "  ✗ beta now downloads from an unexpected host: $url"; return 1; }
  got=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url --unpack "$url" 2>/dev/null)")
  [[ "$got" == "$want" ]] || { echo "  ✗ zen beta: pinned $want but the release serves $got"; return 1; }
  echo "  ✓ zen beta hash matches the official release"
}
# claude-code-nix: compare the pinned linux-x64 hash with the checksum Anthropic publishes in the release manifest.
verify_claude_code_nix() {
  local ref=$1 ver want got
  ver=$(git show "$ref:package.nix" | sed -nE 's/^ *version = "([^"]+)";.*/\1/p' | head -1)
  want=$(git show "$ref:package.nix" | sed -nE 's/^ *"linux-x64" = "([^"]+)";.*/\1/p' | head -1)
  got=$(curl -fsS "https://downloads.claude.ai/claude-code-releases/$ver/manifest.json" | jq -r '.platforms["linux-x64"].checksum')
  [[ -n "$want" && -n "$got" ]] || { echo "  ✗ claude-code $ver: could not read pinned hash or manifest"; return 1; }
  [[ "$(nix hash convert --hash-algo sha256 --to base16 --from nix32 "$want")" == "$got" ]] \
    || { echo "  ✗ claude-code $ver: pinned hash differs from Anthropic's manifest checksum"; return 1; }
  echo "  ✓ claude-code $ver hash matches Anthropic's published checksum"
}
verify_sidra() {
  local ref=$1 ver want got
  ver=$(git show "$ref:package.json" | jq -r .version)
  want=$(git show "$ref:nix/linux.nix" | grep -A1 "linux-amd64.deb" | sed -nE 's/.*hash = "([^"]+)".*/\1/p' | head -1)
  got=$(nix hash convert --hash-algo sha256 --to sri \
    "$(nix-prefetch-url "https://github.com/wimpysworld/sidra/releases/download/$ver/Sidra-$ver-linux-amd64.deb" 2>/dev/null)")
  [[ "$got" == "$want" ]] || { echo "  ✗ sidra $ver: pinned $want but the release serves $got"; return 1; }
  echo "  ✓ sidra $ver release .deb hash matches the pinned hash"
}

# scan_diff: heuristics over the lines the upstream added since the merge-base. Prints findings; returns 1 on hard fails.
scan_diff() {
  local excl=(':!*.md' ':!test' ':!tests' ':!docs' ':!wiki' ':!pages' ':!assets/*.png' ':!*.lock' ':!package-lock.json')
  local added hosts_old hosts_new flags sens
  added=$(git diff -U0 HEAD...upstream/"$1" -- . "${excl[@]}" | grep -E '^\+[^+]' || true)

  sens=$(git diff --name-only HEAD...upstream/"$1" | grep -E '(^|/)(flake\.(nix|lock)|[^/]+\.nix|package\.json|Dockerfile|install\.sh|.*\.sh|\.github/workflows/.*|static\.json)$' || true)
  [[ -n "$sens" ]] && { echo "  sensitive files changed:"; sed 's/^/    /' <<<"$sens" | head -25; }

  hosts_old=$(git grep -ohE 'https?://[A-Za-z0-9._-]+' HEAD 2>/dev/null | sort -u || true)
  hosts_new=$(grep -oE 'https?://[A-Za-z0-9._-]+' <<<"$added" | sort -u || true)
  hosts_new=$(comm -13 <(echo "$hosts_old") <(echo "$hosts_new") | grep -vE 'w3\.org|schema|example\.' || true)
  [[ -n "$hosts_new" ]] && { echo "  NEW hosts in added code (check each is expected):"; sed 's/^/    /' <<<"$hosts_new" | head -25; }

  flags=$(grep -iE 'curl[^|]*\|[^|]*(sh|bash)|wget[^|]*\|[^|]*(sh|bash)|base64 +(-d|--decode)|\beval\(|new Function\(|nodeIntegration: *true|contextIsolation: *false|webSecurity: *false|sandbox: *false|--no-sandbox|ignore-certificate|disable-web-security|child_process|pull_request_target|--privileged|SYS_ADMIN|chmod \+s|authorized_keys|\.ssh/|id_rsa' <<<"$added" | cut -c1-160 | head -20 || true)
  [[ -n "$flags" ]] && { echo "  RED-FLAG patterns in added lines (review each):"; sed 's/^/    /' <<<"$flags"; }
  [[ -z "$sens$hosts_new$flags" ]] && echo "  no heuristic findings"
  return 0
}

sync_fork() {
  local fork=$1 info parent pbranch branch pstate cmp ahead behind tmp
  info=$(gh api "repos/$fork" --jq '[.parent.full_name, .parent.default_branch, .default_branch] | @tsv')
  IFS=$'\t' read -r parent pbranch branch <<<"$info"
  [[ -n "$parent" ]] || { echo "✗ $fork has no upstream (not a fork)" >&2; return 1; }
  cmp=$(gh api "repos/$fork/compare/$branch...${parent%%/*}:$pbranch" --jq '[.ahead_by, .behind_by] | @tsv')
  IFS=$'\t' read -r ahead behind <<<"$cmp"
  if [[ "$ahead" == 0 ]]; then
    echo "✓ $fork is up to date with $parent"
    return
  fi
  pstate=$(gh api "repos/$parent" --jq 'if .archived then "ARCHIVED upstream" else "" end')
  echo "↑ $fork is $ahead commit(s) behind $parent${behind:+ ($behind fork-only)} ${pstate:+— $pstate}"
  $check_only && return

  tmp=$(mktemp -d)
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" RETURN
  # Untrusted code: only read through git, never build or run anything from it.
  git clone -q --filter=blob:none "https://github.com/$fork.git" "$tmp/repo"
  (
    cd "$tmp/repo"
    git remote add upstream "https://github.com/$parent.git"
    git fetch -q upstream "$pbranch"
    git log --format='    %h %an: %s' HEAD..upstream/"$pbranch" | head -12
    echo "  $(git diff --shortstat HEAD...upstream/"$pbranch")"
    scan_diff "$pbranch"
    case ${fork#*/} in
      dbt-fusion-nix) verify_dbt_fusion_nix "upstream/$pbranch" ;;
      sidra) verify_sidra "upstream/$pbranch" ;;
      zen-browser-flake) verify_zen_browser_flake "upstream/$pbranch" ;;
      claude-code-nix) verify_claude_code_nix "upstream/$pbranch" ;;
    esac
  ) || { echo "✗ $fork: verification failed — NOT syncing" >&2; return 1; }

  if ! $yes; then
    read -r -p "  Merge $parent into $fork ($branch)? [y/N] " ans </dev/tty
    [[ "$ans" == [yY] ]] || { echo "  skipped $fork"; return; }
  fi
  gh api -X POST "repos/$fork/merge-upstream" -f branch="$branch" --jq '"  ✓ \(.message) (\(.merge_type))"'
}

rc=0
if $do_packages; then
  claude_desktop || rc=1
  rstudio || rc=1
fi
if $do_forks; then
  for f in "${forks[@]}"; do sync_fork "$f" || rc=1; done
fi
exit $rc
