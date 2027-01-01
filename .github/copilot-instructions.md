# GitHub Copilot Code Review Instructions

This is a **public** NixOS + Home Manager configuration repository for a hardened workstation (`x86_64-linux`). Prioritize security, privacy, and leak prevention above style nits.

## 1. Privacy & Leak Prevention (Highest Priority)

Flag and request changes for any of the following in a diff:

- **IP addresses & hostnames:** Any hardcoded public IPv4/IPv6 address, Tailscale CGNAT address (RFC 6598), private LAN IP (outside explicitly documented allowlisted entries in `.gitleaks.toml`), or personal DDNS hostname.
- **Hardware & personal identifiers:** MAC addresses, personal email addresses (git config must use `133902786+0xr3x@users.noreply.github.com`), USBGuard device rules or hardware serial numbers (`/var/lib/usbguard/rules.conf` must remain local), or machine-specific secrets.
- **Credentials & keys:** API keys, OAuth tokens, passwords, WireGuard `PrivateKey`/`PresharedKey`, SSH private keys, Wi-Fi PSKs, `.env` values, or credentials embedded in URLs/scripts. Secrets must stay in `/var/lib/secrets/*` (root-only) or 1Password, never in git or the world-readable Nix store.
- **Scanner bypasses:** Any unexplained additions to `.gitleaks.toml` allowlists, `# gitleaks:allow` comments, or changes that weaken `.githooks/` or `.github/workflows/check.yml`.

## 2. NixOS Hardening Regressions

Flag any change that weakens the existing security posture:

- Opening unnecessary firewall ports or weakening `nftables` deny-by-default rules (`modules/system/security.nix`)
- Expanding `nix.settings.trusted-users` beyond `[ "root" ]`
- Switching Podman from rootless to rootful or adding the user to the `docker`/`podman` group (`modules/system/virtualisation.nix`)
- Storing raw SSH private keys on disk instead of using the 1Password SSH agent (`modules/home/git.nix`)
- Weakening Flatpak sandboxing (e.g. granting network access to WPS Office in `modules/home/flatpak.nix`)
- Adding unpinned GitHub Actions (workflow `uses:` entries must be pinned to full commit SHAs) or overly broad workflow `permissions:`

## 3. Repository Conventions

- Keep NixOS system modules in `modules/system/*.nix` and Home Manager modules in `modules/home/*.nix`.
- Vendor `.deb` packages (`claude-desktop.nix`, `rstudio.nix`) must keep pinned versions and SRI hashes.
- Shell scripts and `.githooks/*` must remain `shellcheck`-clean (`set -euo pipefail`, properly quoted variables).
