# NixOS Configuration

Personal flake-based NixOS + Home Manager configuration for a ThinkPad (`x86_64-linux`).

## System

- **OS**: NixOS (`nixos-unstable` + `nixos-26.11` fallback) with Flakes and Home Manager
- **Desktop**: KDE Plasma 6 (Wayland) + Kitty
- **Hardware**: Intel ThinkPad, NVMe, LUKS full-disk encryption
- **Power**: Intel `thermald`, TLP Alder Lake profile, `zramSwap`, and encrypted swap-file `suspend-then-hibernate`
- **Hardening**: `nftables` deny-by-default firewall, USBGuard (local rules), sandboxed WPS Office Flatpak (`!network`), rootless Podman, 1Password SSH agent + signed commits, `umask 077`, kernel/network hardening sysctls, VT-d IOMMU, DNS-over-TLS, LLMNR disabled, MAC randomization

## Structure

```text
flake.nix                   # Flake inputs and ThinkPad system definition
configuration.nix           # Core NixOS settings
home.nix                    # Home Manager packages and desktop entries
hardware-configuration.nix  # Machine hardware config (tracked for flake eval)
bump-versions.sh            # Update vendor .deb packages and audit personal flake forks
AGENTS.md                   # Shared instructions for AI coding agents
CLAUDE.md                   # Claude Code entrypoint (@AGENTS.md + .claude/ notes)
.claude/                    # Claude Code read-only allowlist, credential denies, /rebuild command
.github/workflows/check.yml # CI running `nix flake check --no-build`

modules/
├── system/
│   ├── desktop.nix         # KDE Plasma 6, Flatpak, fonts, Wayland env
│   ├── hardware.nix        # PipeWire, Bluetooth, fingerprint, GPU, udev
│   ├── networking.nix      # NetworkManager, systemd-resolved (DoT), MAC randomization
│   ├── power.nix           # TLP, thermald, zramSwap, hibernation swap file
│   ├── security.nix        # Firewall, USBGuard, 1Password, umask, kernel hardening
│   └── virtualisation.nix  # Rootless Podman (docker-compat), nix-ld
└── home/
    ├── claude-desktop.nix  # Claude Desktop repackaged from Anthropic's .deb
    ├── claude-devcontainer.nix # devc wrapper for claude-code-devcontainer
    ├── dbt.nix             # dbt Fusion CLI/LSP and project scaffolding helpers
    ├── devenv.nix          # Per-project container dev workflow (devc fork)
    ├── flatpak.nix         # All Flatpak apps, Brave flags, and sandbox overrides
    ├── git.nix             # Git settings and 1Password SSH signing
    ├── rstudio.nix         # RStudio repackaged from Posit's .deb
    ├── shell.nix           # Bash, Starship, atuin, fzf, direnv, zoxide
    └── terminal.nix        # Kitty configuration

WORKFLOWS.md                # Containerized development workflows
docs/
├── dbt-setup.md            # dbt Fusion CLI/LSP setup
└── dev-env-setup.md        # dev-env container setup guide
```

## Quick Start

```bash
# Clone
git clone git@github.com:0xr3x/nixos-config.git ~/nixos-config

# On a different machine, regenerate hardware-configuration.nix and update hostname/user
nixos-generate-config --show-hardware-config > ~/nixos-config/hardware-configuration.nix

# Build and switch
sudo nixos-rebuild switch --flake ~/nixos-config#thinkpad
```

## Common Commands

```bash
# System (via nh; NH_FLAKE=~/nixos-config)
rebuild               # nh os switch
update                # nh os switch --update
cleanup               # nh clean all --keep 5

# Flake & vendor package updates
nix flake check --no-build
./bump-versions.sh --check

# Power
bat-check             # acpi -b
bright                # brightnessctl

# Containerized dev environments (see WORKFLOWS.md)
devenv shell          # Start container for current project
devenv shell --3000   # Expose port 3000
devenv ps             # List running dev containers
devenv stop           # Stop current project's container
```

## AI-Assisted Workflow

This system is maintained with AI coding agents (Claude Code, Antigravity, Copilot) using a human-gated declarative loop:

- **Shared agent instructions**: [AGENTS.md](AGENTS.md) is discovered automatically by Antigravity, GitHub Copilot, and other `AGENTS.md`-compatible tools; [CLAUDE.md](CLAUDE.md) imports it via `@AGENTS.md` alongside [.claude/settings.json](.claude/settings.json) (read-only command allowlist + credential path denies) and [.claude/commands/rebuild.md](.claude/commands/rebuild.md).
- **Safe validation before touching the OS**: Agents edit `.nix` modules and verify evaluation with `nix flake check --no-build` (also enforced in CI by [.github/workflows/check.yml](.github/workflows/check.yml)).
- **Human privilege boundary**: Agents never get `sudo`—every change goes through `git diff` review, 1Password-signed commits, and interactive fingerprint/password authentication for `nh os switch`, with atomic NixOS bootloader generations as rollback.

## Maintenance

- **Garbage collection**: Weekly automatic `programs.nh.clean` (`--keep-since 30d --keep 5`) + weekly `nix.optimise`.
- **Updates**: Run `update` (`nh os switch --update`) manually so `nvd` package diffs can be reviewed and `flake.lock` commits signed.
- **Vendor `.deb` packages & forks**: `./bump-versions.sh` checks Anthropic/Posit releases and audits upstream diffs/hashes before merging forks.

## License

MIT
