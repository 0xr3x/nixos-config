# NixOS Configuration

[![Nix Flake Check](https://github.com/0xr3x/nixos-config/actions/workflows/check.yml/badge.svg)](https://github.com/0xr3x/nixos-config/actions/workflows/check.yml)
[![NixOS](https://img.shields.io/badge/NixOS-unstable%20%2B%2026.11-5277C3?logo=nixos&logoColor=white)](https://nixos.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Flake-based NixOS and Home Manager configuration for home workstation. Everything from kernel parameters and firewall rules to KDE Plasma theming, encrypted secrets, and sandboxed dev tooling lives in version-controlled Nix modules.

For the threat model, trade-offs, and runtime verification commands, see [SECURITY.md](SECURITY.md). For day-to-day development and sandboxing, see [WORKFLOWS.md](WORKFLOWS.md).

## Architecture

```mermaid
flowchart TB
  subgraph Gov["AI-Assisted Governance & Supply Chain"]
    direction LR
    Agent["AI Agents (AGENTS.md + 90 Claude deny rules)"] --> Hooks["Local .githooks (gitleaks)"]
    Hooks --> CI["Signed PR + SHA-Pinned CI (check.yml / weekly-update.yml)"]
    CI --> Human["Human Review + Interactive sudo-rs (nh os switch)"]
  end

  subgraph Iso["Workload Isolation"]
    direction LR
    Bwrap["Bubblewrap Agent Sandbox (ephemeral HOME, ro .git/hooks)"]
    Flatpak["Hardened Flatpaks (writeMode=replace)"]
    Podman["Rootless Podman (user socket, no docker group)"]
  end

  subgraph Host["Hardened NixOS Host"]
    direction LR
    Net["nftables Deny-by-Default + Strict DoT (~.) + IP-NTP"]
    Sec["USBGuard + sudo-rs + AppArmor + agenix (PQ)"]
    Bak["Nightly Encrypted Restic (root-only repositoryFile)"]
  end

  subgraph Boot["Boot & Storage"]
    direction LR
    LUKS["LUKS2 Full-Disk Encryption + Encrypted Swap"]
    UEFI["systemd-boot (editor=false) + VT-d IOMMU (strict)"]
  end

  Gov --> Host
  Host --> Iso
  Boot --> Host
```

## Overview

| Area | Setup |
| :--- | :--- |
| OS | NixOS (`nixos-unstable`, `nixos-26.11` fallback) with Flakes and Home Manager |
| Desktop | KDE Plasma 6 on Wayland, Kitty, and declarative Dracula/Alucard day/night theming (including Obsidian) |
| Hardware & Power | Intel Alder Lake laptop, NVMe, LUKS2 full-disk encryption, `thermald`, TLP, `zramSwap`, and encrypted `suspend-then-hibernate` |
| Security | `nftables`, USBGuard, `sudo-rs`, AppArmor, post-quantum `agenix` (`ML-KEM-768 + X25519`), `users.mutableUsers = false`, strict DoT (`Domains = ~.`) with IP-NTP bootstrap, hardened Flatpaks, Bubblewrap agent sandboxes, and rootless Podman |
| Backups | Nightly encrypted `restic` snapshots via a root-only `repositoryFile` and `agenix`-managed password |

## Desktop

KDE Plasma 6 on Wayland with declarative Dracula theming (automatically switching to Alucard in daylight) across Plasma, Kitty, `btop`, VS Code, and Obsidian ([modules/home/theme.nix](modules/home/theme.nix)).

| Desktop & Launcher | Terminal (`kitty` + `btop`) |
| :---: | :---: |
| ![KDE Plasma 6 Dracula desktop](docs/assets/desktop-dracula.jpg) | ![Kitty and btop with Dracula theme](docs/assets/desktop-btop.jpg) |

## Layout

```text
flake.nix                   # Flake inputs, devShell, and system definition
configuration.nix           # Core NixOS settings
home.nix                    # Home Manager packages and desktop entries
hardware-configuration.nix  # Machine hardware config (tracked for flake eval)
statix.toml                 # Statix linter config
bump-versions.sh            # Update vendor binaries in packages/sources.json and check nix-flatpak pin
packages/
└── sources.json            # Pinned versions, URLs, and SRI SHA-256 hashes for vendor binaries
secrets/
├── secrets.nix             # Post-quantum age public-key recipient manifest (agenix)
└── *.age                   # Encrypted secrets decrypted at boot into /run/agenix
SECURITY.md                 # Threat model, controls, trade-offs, and verification checks
AGENTS.md                   # Shared instructions for AI coding agents
CLAUDE.md                   # Claude Code entrypoint (@AGENTS.md + .claude/ notes)
.claude/                    # Read-only command allowlist, 90 path denies, /rebuild command
.gitleaks.toml              # Secret, IP, MAC, and personal-email scan rules
.githooks/
├── pre-commit              # Blocks sensitive files, checks age headers, runs gitleaks
└── pre-push                # Runs gitleaks on outgoing commits
.github/
├── copilot-instructions.md # PR review rules for leak checks and hardening regressions
├── dependabot.yml          # Weekly GitHub Actions updates
└── workflows/
    ├── check.yml           # Runs flake check, statix, deadnix, shellcheck, zizmor, gitleaks
    └── weekly-update.yml   # Weekly rolling flake and vendor-package update PR

modules/
├── system/
│   ├── backup.nix          # Nightly restic backups via root-only repositoryFile
│   ├── desktop.nix         # KDE Plasma 6, Flatpak, fonts, Wayland env
│   ├── hardware.nix        # PipeWire, Bluetooth, fingerprint, GPU, udev, initrd rtc_cmos
│   ├── networking.nix      # NetworkManager, systemd-resolved (strict DoT), IP-NTP, MAC randomization
│   ├── power.nix           # TLP, thermald, zramSwap, hibernation swap file
│   ├── secrets.nix         # Post-quantum agenix secrets + users.mutableUsers = false
│   ├── security.nix        # Firewall, USBGuard, sudo-rs, AppArmor, daemon sandboxing, sysctls, assertions
│   └── virtualisation.nix  # Rootless Podman (docker-compat), nix-ld
└── home/
    ├── claude-desktop.nix  # Claude Desktop repackaged from Anthropic's .deb
    ├── dbt.nix             # dbt Fusion CLI/LSP and project helpers
    ├── flatpak.nix         # Flatpak apps, Brave flags, and sandbox overrides
    ├── git.nix             # Git settings, repo-scoped .githooks, 1Password SSH signing
    ├── rstudio.nix         # RStudio repackaged from Posit's .deb
    ├── sandbox.nix         # Bubblewrap agent-sandbox and claude-sandbox wrappers
    ├── security.nix        # KDE Klipper clipboard hardening
    ├── shell.nix           # Bash, Starship, atuin, fzf, direnv, zoxide, DOCKER_HOST
    ├── sidra.nix           # Sidra Apple Music client (FHS env)
    ├── terminal.nix        # Kitty configuration
    ├── theme.nix           # Declarative Dracula/Alucard day/night theming
    └── zen-browser.nix     # Zen Browser repackaged from upstream tarball

WORKFLOWS.md                # NixOS-native development, sandboxing, and Podman workflows
docs/
├── assets/                 # Desktop screenshots
└── dbt-setup.md            # dbt Fusion CLI/LSP setup
```

## Adapting to Another Machine

This repository targets my personal machine directly. Before applying it elsewhere, update the LUKS UUID (`configuration.nix` and `hardware-configuration.nix`), username (`rex`), Git signing key and email (`modules/home/git.nix`), and `agenix` public keys (`secrets/secrets.nix`). You also need to provision `/var/lib/agenix/host.key`, `/var/lib/secrets/restic-workstation-repo`, and `/var/lib/usbguard/rules.conf` locally, and adjust the swap size in `modules/system/power.nix`.

```bash
git clone https://github.com/0xr3x/nixos-config.git ~/nixos-config
nixos-generate-config --show-hardware-config > ~/nixos-config/hardware-configuration.nix
sudo nixos-rebuild switch --flake ~/nixos-config#workstation
```

## Common Commands

```bash
# System (via nh; NH_FLAKE=~/nixos-config)
rebuild                       # nh os switch
update                        # nh os switch --update
cleanup                       # nh clean all --keep 5

# Validation & vendor updates
nix flake check --no-build
nix develop                   # Local lint/audit shell (statix, deadnix, shellcheck, gitleaks, zizmor, age)
./bump-versions.sh --check

# Power
bat-check                     # acpi -b
bright                        # brightnessctl

# Sandboxed AI agents & local services (see WORKFLOWS.md)
claude-sandbox                # Run Claude Code isolated to $PWD with ephemeral $HOME
agent-sandbox --offline <cmd> # Run any CLI isolated to $PWD with no network
docker-compose up -d          # Start rootless Podman services for a project
```

## AI-Assisted Maintenance

I maintain this repo with AI coding agents (Claude Code, Antigravity, Copilot) behind a strict privilege boundary.

Agents read [AGENTS.md](AGENTS.md), edit Nix modules, and validate changes with `nix flake check --no-build`. Every change goes through local [.githooks/pre-commit](.githooks/pre-commit) and [.githooks/pre-push](.githooks/pre-push) scans, a human-signed commit, a pull request checked by [.github/workflows/check.yml](.github/workflows/check.yml) (`statix`, `deadnix`, `shellcheck`, `zizmor`, `gitleaks`), and an interactive `nh os switch` on the host.

## Maintenance

Weekly automatic `programs.nh.clean` (`--keep-since 30d --keep 5`) and `nix.optimise` handle garbage collection. Flake inputs and vendor binaries update either manually (`update` / `./bump-versions.sh`) or through the Monday PR opened by [.github/workflows/weekly-update.yml](.github/workflows/weekly-update.yml), which verifies vendor SHA-256 digests before updating `packages/sources.json` and checks the pinned `nix-flatpak` commit.

## License

MIT
