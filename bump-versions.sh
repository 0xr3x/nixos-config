#!/usr/bin/env bash
# Bump the pinned version + hash of every package repackaged from a vendor download
# (these aren't in nixpkgs, so `nix flake update` never touches them).
#
#   ./bump-versions.sh                 bump packages, then sync the 0xr3x forks with their upstreams
#   ./bump-versions.sh --check         only report what is outdated, change nothing
#   ./bump-versions.sh --packages-only / --forks-only
#   ./bump-versions.sh --yes           don't ask before syncing a fork (checks still run and can still abort)
#
# Forks: before a fork is merged with its upstream, the incoming diff is scanned for red flags (new hosts,
# curl|sh, eval, weakened Electron settings, ...) and, where the fork pins binaries, the pinned hashes are
# re-checked against what the vendor actually serves. You then confirm (or pass --yes). The scan is a heuristic
# aid, not a substitute for reading the diff it prints. After syncing a fork, refresh flake.lock:
#   nix flake update sidra dbt-fusion
#
# After a package bump: review `git diff`, then run `rebuild`.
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

validate_ver() {
  local label=$1 ver=$2
  [[ "$ver" =~ ^[0-9A-Za-z._+-]+$ && "$ver" != *..* ]] || {
    echo "✗ $label: refusing suspicious version string: '$ver'" >&2
    return 1
  }
}

validate_url() {
  local label=$1 url=$2
  if [[ -z "$url" || "$url" == *..* || "$url" =~ [[:space:]?#] ]]; then
    echo "✗ $label: refusing suspicious URL: '$url'" >&2
    return 1
  fi
}

# bump <name> <nix file> <new version> <url> <expected sha256 hex | UNVERIFIED>
bump() {
  local name=$1 file=$2 new=$3 url=$4 expect=${5:-}
  validate_ver "$name" "$new" || return 1
  validate_url "$name" "$url" || return 1
  if [[ "$expect" != "UNVERIFIED" && ! "$expect" =~ ^[0-9a-f]{64}$ ]]; then
    echo "✗ $name: refusing missing or malformed expected sha256 (pass UNVERIFIED explicitly if vendor publishes none): '$expect'" >&2
    return 1
  fi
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
  if [[ "$expect" != "UNVERIFIED" && "$hex" != "$expect" ]]; then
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
  local idx fn ver sum
  idx=$(curl -fsS "$base/dists/stable/main/binary-amd64/Packages")
  fn=$(grep '^Filename:' <<<"$idx" | cut -d' ' -f2 | sort -V | tail -1)
  [[ "$fn" =~ ^pool/main/c/claude-desktop/claude-desktop_[0-9A-Za-z._+-]+_amd64\.deb$ && "$fn" != *..* ]] || {
    echo "✗ claude-desktop: unexpected apt Filename: '$fn'" >&2
    return 1
  }
  ver=$(sed -E 's|.*_([^_]+)_amd64\.deb|\1|' <<<"$fn")
  sum=$(awk -v f="$fn" '/^Filename:/{m=($2==f)} m&&/^SHA256:/{print $2; exit}' <<<"$idx")
  [[ "$sum" =~ ^[0-9a-f]{64}$ ]] || {
    echo "✗ claude-desktop: missing or malformed SHA256 in apt index for $fn: '$sum'" >&2
    return 1
  }
  bump claude-desktop modules/home/claude-desktop.nix "$ver" "$base/$fn" "$sum"
}

# RStudio: Posit's "latest" URL redirects to the versioned .deb. Posit publishes no checksum for it.
rstudio() {
  local loc ver
  loc=$(curl -fsSI https://rstudio.org/download/latest/stable/desktop/jammy/rstudio-latest-amd64.deb \
    | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}' | tail -1)
  ver=$(sed -E 's|.*/rstudio-(.+)-amd64\.deb|\1|' <<<"$loc")
  validate_ver "rstudio" "$ver" || return 1
  validate_url "rstudio" "$loc" || return 1
  [[ "$loc" == https://s3.amazonaws.com/rstudio-desktop/* || "$loc" == https://download1.rstudio.org/* ]] \
    || { echo "✗ rstudio: unexpected redirect URL: $loc" >&2; return 1; }
  echo "  ⚠ rstudio: Posit publishes no SHA256 checksum; download relies on TLS only (UNVERIFIED)" >&2
  bump rstudio modules/home/rstudio.nix "$ver" "$loc" UNVERIFIED
}

# ---- forks -----------------------------------------------------------------------------------------------------

# Forks referenced by this config. The upstream is looked up from GitHub (the fork's parent).
forks=(0xr3x/zen-browser-flake 0xr3x/sidra 0xr3x/dbt-fusion-nix 0xr3x/devc)

# Per-fork verifiers: re-check pinned binary hashes in the incoming tree against what the vendor serves.
# Run inside the clone, which is checked out at the fork's HEAD with `upstream/<branch>` fetched. Return non-zero to abort.
verify_dbt_fusion_nix() {
  local ref=$1 sys=x86_64-unknown-linux-gnu comp url ver full_url want got
  for comp in dbt lsp; do
    url=$(git show "$ref:static.json" | jq -r ".$comp.url")
    ver=$(git show "$ref:static.json" | jq -r ".$comp.version")
    want=$(git show "$ref:static.json" | jq -r ".$comp.hashes[\"$sys\"]")
    validate_ver "$comp" "$ver" || return 1
    [[ "$url" == https://public.cdn.getdbt.com/* ]] \
      || { echo "  ✗ $comp now downloads from an unexpected host: $url" >&2; return 1; }
    full_url="$url-v$ver-$sys.tar.gz"
    validate_url "$comp" "$full_url" || return 1
    got=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url "$full_url" 2>/dev/null)")
    [[ "$got" == "$want" ]] || { echo "  ✗ $comp $ver: pinned $want but CDN serves $got" >&2; return 1; }
    echo "  ✓ $comp $ver hash matches what the dbt CDN serves"
  done
}
# zen-browser-flake: `packages.default` is the official-release `beta` variant (the `twilight` variant is re-hosted on the
# flake author's own GitHub releases, which this config doesn't use). Linux tarballs are hashed unpacked.
verify_zen_browser_flake() {
  local ref=$1 url ver want got
  url=$(git show "$ref:sources.json" | jq -r '.variants.beta["x86_64-linux"].url')
  ver=$(git show "$ref:sources.json" | jq -r '.variants.beta["x86_64-linux"].version')
  want=$(git show "$ref:sources.json" | jq -r '.variants.beta["x86_64-linux"].sha256')
  validate_ver "zen beta" "$ver" || return 1
  validate_url "zen beta" "$url" || return 1
  [[ "$url" == https://github.com/zen-browser/desktop/releases/download/* ]] \
    || { echo "  ✗ beta now downloads from an unexpected host: $url" >&2; return 1; }
  got=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url --unpack "$url" 2>/dev/null)")
  [[ "$got" == "$want" ]] || { echo "  ✗ zen beta: pinned $want but the release serves $got" >&2; return 1; }
  echo "  ✓ zen beta $ver hash matches the official release"
}
verify_sidra() {
  local ref=$1 ver url want got
  ver=$(git show "$ref:package.json" | jq -r .version)
  validate_ver "sidra" "$ver" || return 1
  url="https://github.com/wimpysworld/sidra/releases/download/$ver/Sidra-$ver-linux-amd64.deb"
  validate_url "sidra" "$url" || return 1
  want=$(git show "$ref:nix/linux.nix" | grep -A1 "linux-amd64.deb" | sed -nE 's/.*hash = "([^"]+)".*/\1/p' | head -1)
  got=$(nix hash convert --hash-algo sha256 --to sri \
    "$(nix-prefetch-url "$url" 2>/dev/null)")
  [[ "$got" == "$want" ]] || { echo "  ✗ sidra $ver: pinned $want but the release serves $got" >&2; return 1; }
  echo "  ✓ sidra $ver release .deb hash matches the pinned hash"
}

# scan_diff: heuristics over the lines the upstream added since the merge-base. Prints findings; returns 1 on hard fails.
scan_diff() {
  local excl=(':!*.md' ':!test' ':!tests' ':!docs' ':!wiki' ':!pages' ':!assets/*.png' ':!*.lock' ':!package-lock.json')
  local added hosts_old hosts_new flags sens
  added=$(git diff -U0 HEAD...upstream/"$1" -- . "${excl[@]}" | grep -E '^\+[^+]' || true)

  sens=$(git diff --name-only HEAD...upstream/"$1" | grep -E '(^|/)(flake\.(nix|lock)|[^/]+\.nix|package\.json|Dockerfile|Makefile|docker-compose.*\.ya?ml|devcontainer\.json|install\.sh|.*\.sh|\.github/workflows/.*|static\.json|sources\.json)$' || true)
  [[ -n "$sens" ]] && { echo "  sensitive files changed:"; printf '%s\n' "$sens" | sed 's/^/    /' | head -25; }

  hosts_old=$(git grep -ohE 'https?://[A-Za-z0-9._-]+' HEAD 2>/dev/null | sort -u || true)
  hosts_new=$(grep -oE 'https?://[A-Za-z0-9._-]+' <<<"$added" | sort -u || true)
  hosts_new=$(comm -13 <(echo "$hosts_old") <(echo "$hosts_new") | grep -vE 'w3\.org|schema|example\.' || true)
  [[ -n "$hosts_new" ]] && { echo "  NEW hosts in added code (check each is expected):"; printf '%s\n' "$hosts_new" | sed 's/^/    /' | head -25; }

  flags=$(grep -iE 'curl[^|]*\|[^|]*(sh|bash)|wget[^|]*\|[^|]*(sh|bash)|base64 +(-d|--decode)|\beval\(|new Function\(|nodeIntegration: *true|contextIsolation: *false|webSecurity: *false|sandbox: *false|--no-sandbox|ignore-certificate|disable-web-security|child_process|pull_request_target|--privileged|SYS_ADMIN|chmod \+s|authorized_keys|\.ssh/|id_rsa' <<<"$added" | cut -c1-160 | head -20 || true)
  if [[ -n "$flags" ]]; then
    echo "  RED-FLAG patterns in added lines (review each):"
    printf '%s\n' "$flags" | sed 's/^/    /'
    return 1
  fi
  [[ -z "$sens$hosts_new" ]] && echo "  no heuristic findings"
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
  # Untrusted code: never check out a working tree or build/run anything from it.
  git clone -q --no-checkout --filter=blob:none "https://github.com/$fork.git" "$tmp/repo"
  (
    cd "$tmp/repo" || exit 1
    git remote add upstream "https://github.com/$parent.git" || exit 1
    git fetch -q upstream "$pbranch" || exit 1
    git log --format='    %h %an: %s' HEAD..upstream/"$pbranch" | head -12
    echo "  $(git diff --shortstat HEAD...upstream/"$pbranch")"
    sub_rc=0
    scan_diff "$pbranch" || sub_rc=1
    case ${fork#*/} in
      dbt-fusion-nix) verify_dbt_fusion_nix "upstream/$pbranch" || sub_rc=1 ;;
      sidra) verify_sidra "upstream/$pbranch" || sub_rc=1 ;;
      zen-browser-flake) verify_zen_browser_flake "upstream/$pbranch" || sub_rc=1 ;;
    esac
    exit "$sub_rc"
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
