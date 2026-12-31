#!/usr/bin/env bash
# Check and bump the pinned versions + SRI SHA-256 hashes of all vendor-repackaged
# binaries in packages/sources.json (these are not in nixpkgs, so `nix flake update`
# never touches them), and check whether a newer nix-flatpak release is available.
#
# Usage:
#   ./bump-versions.sh                     update packages/sources.json in place
#   ./bump-versions.sh --check             only report what is outdated, change nothing
#   ./bump-versions.sh --non-interactive   non-interactive mode (no prompts; safe for CI)
#
# After bumping: review `git diff packages/sources.json`, then run `rebuild`.
set -euo pipefail
cd "$(dirname "$0")"

MANIFEST="packages/sources.json"
FLAKE_NIX="flake.nix"

check_only=false
non_interactive=false
for arg in "$@"; do
  case "$arg" in
    --check) check_only=true ;;
    --non-interactive) non_interactive=true ;;
    -h|--help)
      sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

# Always non-interactive (no /dev/tty prompts); keep flag explicit for CI callers.
: "$non_interactive"

for cmd in curl jq sha256sum base64 tar; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "✗ required tool not found: $cmd" >&2
    exit 1
  }
done

[[ -f "$MANIFEST" ]] || {
  echo "✗ manifest not found: $MANIFEST" >&2
  exit 1
}

tmpfiles=()
# shellcheck disable=SC2317,SC2329 # invoked via EXIT trap
cleanup() {
  if ((${#tmpfiles[@]} > 0)); then
    rm -f -- "${tmpfiles[@]}"
  fi
}
trap cleanup EXIT

make_tmp() {
  local f
  f=$(mktemp "${1:-/tmp/bump-versions.XXXXXX}")
  tmpfiles+=("$f")
  printf '%s\n' "$f"
}

# Call GitHub REST API using GITHUB_TOKEN/GH_TOKEN if set, else authenticated `gh`, else unauthenticated curl.
github_api() {
  local endpoint=$1
  local token=${GITHUB_TOKEN:-${GH_TOKEN:-}}
  if [[ -n "$token" ]]; then
    curl -fsS \
      -H "Accept: application/vnd.github+json" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      -H "Authorization: Bearer $token" \
      "https://api.github.com/$endpoint"
  elif command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    gh api "$endpoint"
  else
    curl -fsS \
      -H "Accept: application/vnd.github+json" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      "https://api.github.com/$endpoint"
  fi
}

# Convert a 64-character hex SHA-256 digest to a Nix SRI hash ("sha256-<base64>").
hex_to_sri() {
  local hex=${1,,} escaped="" i
  [[ "$hex" =~ ^[0-9a-f]{64}$ ]] || return 1
  for ((i = 0; i < 64; i += 2)); do
    escaped+="\\x${hex:i:2}"
  done
  printf 'sha256-%s\n' "$(printf '%b' "$escaped" | base64 | tr -d '\n')"
}

# Atomically update a package entry in packages/sources.json via jq.
write_manifest_entry() {
  local name=$1 ver=$2 url=$3 sri=$4 extra_ff_ver=${5:-}
  local tmp
  tmp=$(make_tmp "$(dirname "$MANIFEST")/.sources.json.XXXXXX")
  if [[ -n "$extra_ff_ver" ]]; then
    jq --arg name "$name" \
       --arg ver "$ver" \
       --arg ff "$extra_ff_ver" \
       --arg url "$url" \
       --arg hash "$sri" \
       '.[$name] = {version: $ver, firefoxVersion: $ff, url: $url, hash: $hash}' \
       "$MANIFEST" >"$tmp"
  else
    jq --arg name "$name" \
       --arg ver "$ver" \
       --arg url "$url" \
       --arg hash "$sri" \
       '.[$name] = {version: $ver, url: $url, hash: $hash}' \
       "$MANIFEST" >"$tmp"
  fi
  mv "$tmp" "$MANIFEST"
}

# Extract Gecko milestone (firefoxVersion) from a verified Zen Browser .tar.xz archive.
extract_zen_firefox_version() {
  local archive=$1 milestone=""
  milestone=$(tar -xJf "$archive" --to-stdout zen/platform.ini 2>/dev/null \
    | sed -n 's/^Milestone=//p' | head -1 | tr -d '[:space:]' || true)
  if [[ -z "$milestone" ]]; then
    milestone=$(tar -xJf "$archive" --to-stdout zen/application.ini 2>/dev/null \
      | sed -n 's/^MaxVersion=//p' | head -1 | tr -d '[:space:]' || true)
  fi
  printf '%s\n' "$milestone"
}

# bump <name> <new version> <url> <expected 64-hex sha256 | UNVERIFIED>
bump() {
  local name=$1 new=$2 url=$3 expect=$4
  [[ "$new" =~ ^[0-9A-Za-z._+-]+$ ]] || {
    echo "✗ $name: refusing suspicious version string: $new" >&2
    return 1
  }
  if [[ "$expect" != "UNVERIFIED" ]]; then
    expect=${expect,,}
    [[ "$expect" =~ ^[0-9a-f]{64}$ ]] || {
      echo "✗ $name: invalid or missing vendor SHA-256 digest: $expect" >&2
      return 1
    }
  fi

  local cur
  cur=$(jq -er --arg name "$name" '.[$name].version' "$MANIFEST")
  if [[ "$cur" == "$new" ]]; then
    if [[ "$expect" == "UNVERIFIED" ]]; then
      echo "✓ $name $cur is up to date (UNVERIFIED — vendor publishes no checksum)"
    else
      echo "✓ $name $cur is up to date"
    fi
    return 0
  fi

  if $check_only; then
    if [[ "$expect" == "UNVERIFIED" ]]; then
      echo "↑ $name $cur → $new available (UNVERIFIED — vendor publishes no checksum)"
    else
      echo "↑ $name $cur → $new available"
    fi
    return 0
  fi

  echo "↑ $name $cur → $new"
  local tmpfile got_hex sri ff_ver=""
  tmpfile=$(make_tmp)
  curl -fsSL -o "$tmpfile" "$url"
  got_hex=$(sha256sum "$tmpfile" | awk '{print $1}')
  got_hex=${got_hex,,}

  if [[ "$expect" == "UNVERIFIED" ]]; then
    echo "  ⚠ $name: UNVERIFIED — vendor publishes no checksum; verify before rebuilding" >&2
  elif [[ "$got_hex" != "$expect" ]]; then
    echo "✗ $name: downloaded sha256 $got_hex does not match vendor's published $expect — aborting" >&2
    return 1
  fi

  sri=$(hex_to_sri "$got_hex")

  if [[ "$name" == "zen-browser" ]]; then
    ff_ver=$(extract_zen_firefox_version "$tmpfile")
    if [[ ! "$ff_ver" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
      ff_ver=$(jq -r '.["zen-browser"].firefoxVersion // ""' "$MANIFEST")
      echo "  ⚠ zen-browser: could not parse firefoxVersion from archive; keeping ${ff_ver:-none}" >&2
    fi
  fi

  write_manifest_entry "$name" "$new" "$url" "$sri" "$ff_ver"
  echo "  $MANIFEST: $name version=$new hash=$sri${ff_ver:+ firefoxVersion=$ff_ver}"
}

# ---- vendor package checks --------------------------------------------------

# Claude Desktop: newest .deb in Anthropic's apt index (publishes SHA256).
claude_desktop() {
  local base="https://downloads.claude.ai/claude-desktop/apt/stable"
  local idx fn ver sum
  idx=$(curl -fsS "$base/dists/stable/main/binary-amd64/Packages")
  fn=$(grep '^Filename:' <<<"$idx" | awk '{print $2}' | sort -V | tail -1)
  [[ "$fn" =~ ^pool/main/c/claude-desktop/claude-desktop_([0-9A-Za-z._+-]+)_amd64\.deb$ ]] || {
    echo "✗ claude-desktop: unexpected apt Filename: $fn" >&2
    return 1
  }
  ver=${BASH_REMATCH[1]}
  sum=$(awk -v f="$fn" '/^Filename:/{m=($2==f)} m&&/^SHA256:/{print $2; exit}' <<<"$idx")
  bump claude-desktop "$ver" "$base/$fn" "$sum"
}

# RStudio: Posit's "latest" URL redirects to the versioned .deb (no published checksum).
rstudio() {
  local loc ver
  loc=$(curl -fsSI "https://rstudio.org/download/latest/stable/desktop/jammy/rstudio-latest-amd64.deb" \
    | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}' | tail -1)
  [[ "$loc" =~ ^https://(s3\.amazonaws\.com/rstudio-desktop|download1\.rstudio\.org)/.*/rstudio-([0-9A-Za-z._+-]+)-amd64\.deb$ ]] || {
    echo "✗ rstudio: unexpected redirect URL: $loc" >&2
    return 1
  }
  ver=${BASH_REMATCH[2]}
  bump rstudio "$ver" "$loc" "UNVERIFIED"
}

# Zen Browser: official latest release on GitHub with native SHA-256 asset digest.
zen_browser() {
  local rel ver url digest
  rel=$(github_api "repos/zen-browser/desktop/releases/latest")
  ver=$(jq -er '.tag_name' <<<"$rel")
  url=$(jq -er '.assets[] | select(.name == "zen.linux-x86_64.tar.xz") | .browser_download_url' <<<"$rel")
  digest=$(jq -er '.assets[] | select(.name == "zen.linux-x86_64.tar.xz") | .digest // ""' <<<"$rel")
  [[ "$url" == https://github.com/zen-browser/desktop/releases/download/* ]] || {
    echo "✗ zen-browser: unexpected download URL: $url" >&2
    return 1
  }
  [[ "$digest" == sha256:* ]] || {
    echo "✗ zen-browser: missing sha256 digest on release asset" >&2
    return 1
  }
  bump zen-browser "$ver" "$url" "${digest#sha256:}"
}

# Sidra: official latest release on GitHub with native SHA-256 asset digest.
sidra() {
  local rel ver asset_name url digest
  rel=$(github_api "repos/wimpysworld/sidra/releases/latest")
  ver=$(jq -er '.tag_name' <<<"$rel")
  ver=${ver#v}
  asset_name="Sidra-${ver}-linux-amd64.deb"
  url=$(jq -er --arg n "$asset_name" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")
  digest=$(jq -er --arg n "$asset_name" '.assets[] | select(.name == $n) | .digest // ""' <<<"$rel")
  [[ "$url" == https://github.com/wimpysworld/sidra/releases/download/* ]] || {
    echo "✗ sidra: unexpected download URL: $url" >&2
    return 1
  }
  [[ "$digest" == sha256:* ]] || {
    echo "✗ sidra: missing sha256 digest on release asset" >&2
    return 1
  }
  bump sidra "$ver" "$url" "${digest#sha256:}"
}

# dbt Fusion: official stable channel (`versions.json` `.latest.tag`) + `.sha256` sidecar.
dbt_fusion() {
  local tag ver url sum
  tag=$(curl -fsS "https://public.cdn.getdbt.com/fs/versions.json" | jq -er '.latest.tag')
  ver=${tag#v}
  [[ "$ver" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
    echo "✗ dbt: refusing non-stable version tag: $tag" >&2
    return 1
  }
  url="https://public.cdn.getdbt.com/fs/cli/fs-v${ver}-x86_64-unknown-linux-gnu.tar.gz"
  sum=$(curl -fsS "${url}.sha256" | awk '{print $1}')
  bump dbt "$ver" "$url" "$sum"
}

# ---- read-only flake pin check ----------------------------------------------

# Compare the pinned nix-flatpak commit SHA in flake.nix against gmodena/nix-flatpak's
# latest release tag (`refs/tags/<tag>`). Read-only: never auto-rewrites flake.nix.
check_nix_flatpak() {
  local pinned tag ref_json obj_type tag_sha
  pinned=$(sed -nE 's|.*nix-flatpak\.url *= *"github:gmodena/nix-flatpak/([0-9a-f]{40})".*|\1|p' "$FLAKE_NIX" | head -1)
  if [[ -z "$pinned" ]]; then
    echo "⚠ nix-flatpak: could not find 40-char commit pin in $FLAKE_NIX" >&2
    return 1
  fi
  tag=$(github_api "repos/gmodena/nix-flatpak/releases/latest" | jq -er '.tag_name')
  ref_json=$(github_api "repos/gmodena/nix-flatpak/git/ref/tags/$tag")
  obj_type=$(jq -er '.object.type' <<<"$ref_json")
  tag_sha=$(jq -er '.object.sha' <<<"$ref_json")
  if [[ "$obj_type" == "tag" ]]; then
    tag_sha=$(github_api "repos/gmodena/nix-flatpak/git/tags/$tag_sha" | jq -er '.object.sha')
  fi
  if [[ "$pinned" == "$tag_sha" ]]; then
    echo "✓ nix-flatpak pinned at ${pinned:0:12} (matches latest release $tag)"
  else
    echo "↑ nix-flatpak pinned at ${pinned:0:12}; latest release $tag is ${tag_sha:0:12} — review diff before updating $FLAKE_NIX"
  fi
}

rc=0
claude_desktop || rc=1
rstudio || rc=1
zen_browser || rc=1
sidra || rc=1
dbt_fusion || rc=1
check_nix_flatpak || rc=1
exit "$rc"
