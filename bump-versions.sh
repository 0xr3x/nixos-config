#!/usr/bin/env bash
# Bump the pinned version + hash of every package repackaged from a vendor download
# (these aren't in nixpkgs, so `nix flake update` / the flake-update timer never touches them).
#
#   ./bump-versions.sh          bump all, editing the .nix files in place
#   ./bump-versions.sh --check  only report what is outdated, change nothing
#
# After a bump: review `git diff`, then ./apply-to-system.sh && rebuild.
#
# To register a new package, add a `latest_<name>` function that prints "<version> <url>" and a `bump` line below.
set -euo pipefail
cd "$(dirname "$0")"

check_only=false
[[ "${1:-}" == "--check" ]] && check_only=true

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

rc=0
claude_desktop || rc=1
rstudio || rc=1
exit $rc
