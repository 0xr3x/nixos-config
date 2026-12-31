# NixOS Configuration

Personal flake-based NixOS + Home Manager configuration for a ThinkPad (`x86_64-linux`).

## Design Philosophy

Built as a reproducible, security-first engineering workstation where every system layer—kernel hardening, firewalling, encrypted backups, desktop theming, and sandboxed dev tooling—is declared in version-controlled Nix modules. Day-to-day maintenance runs through a human-gated AI-assisted workflow with static CI checks, signed commits, leak-prevention hooks, and strict least-privilege boundaries. See [SECURITY.md](SECURITY.md) for the full threat model, deliberate trade-offs, and runtime verification checks.

## System

- **OS**: NixOS (`nixos-unstable` + `nixos-26.11` fallback) with Flakes and Home Manager
- **Desktop**: KDE Plasma 6 (Wayland) + Kitty with declarative Dracula/Alucard automatic day/night theming (including Obsidian)
- **Hardware**: Intel ThinkPad, NVMe, LUKS full-disk encryption
- **Power**: Intel `thermald`, TLP Alder Lake profile, `zramSwap`, and encrypted swap-file `suspend-then-hibernate`
- **Hardening**: `nftables` deny-by-default firewall (LocalSend port closed, Avahi disabled), USBGuard (local rules), `sudo-rs`, `systemd-boot.editor = false`, `allowed-users = ["@wheel"]`, strict `DNSOverTLS`, 1Password CLI (`op`) disabled, hardened Flatpaks (`writeMode = "replace"`, WPS `!network`, Zoom, Teams, Nuclear, Surfshark), Bubblewrap agent sandboxes (`agent-sandbox`/`claude-sandbox`), rootless Podman, 1Password SSH agent + signed commits, `gitleaks`/`.githooks` leak guards, `umask 077`, kernel/network hardening sysctls & NixOS security assertions, VT-d IOMMU, LLMNR disabled, MAC randomization, hardened KDE clipboard ([SECURITY.md](SECURITY.md))
- **Backups**: Nightly encrypted, deduplicated `restic` snapshots via root-only `repositoryFile` (`/var/lib/secrets/restic-thinkpad-repo`) with systemd service hardening

## Structure

```text
flake.nix                   # Flake inputs and ThinkPad system definition
configuration.nix           # Core NixOS settings
home.nix                    # Home Manager packages and desktop entries
hardware-configuration.nix  # Machine hardware config (tracked for flake eval)
statix.toml                 # Statix linter configuration
bump-versions.sh            # Update vendor binaries in packages/sources.json and check nix-flatpak pin
packages/
└── sources.json            # Pinned versions, URLs, and SRI SHA-256 hashes for vendor binaries
SECURITY.md                 # Threat model, controls, trade-offs, and verification guide
AGENTS.md                   # Shared instructions for AI coding agents
CLAUDE.md                   # Claude Code entrypoint (@AGENTS.md + .claude/ notes)
.claude/                    # Claude Code read-only allowlist, credential denies, /rebuild command
.gitleaks.toml              # Public-repo secret, IP, MAC, and personal-email scan rules
.githooks/
├── pre-commit              # Blocks sensitive files and runs gitleaks on staged changes
└── pre-push                # Runs gitleaks on outgoing commits before push
.github/
├── copilot-instructions.md # Code review rules prioritizing leaks and hardening regressions
├── dependabot.yml          # Weekly GitHub Actions dependency updates
└── workflows/
    ├── check.yml           # CI running `nix flake check --no-build`, `statix`, `deadnix`, `shellcheck`, `gitleaks`
    └── weekly-update.yml   # Weekly rolling flake & vendor package update PR workflow

modules/
├── system/
│   ├── backup.nix          # Nightly encrypted restic backups via root-only repositoryFile
│   ├── desktop.nix         # KDE Plasma 6, Flatpak, fonts, Wayland env
│   ├── hardware.nix        # PipeWire, Bluetooth, fingerprint, GPU, udev
│   ├── networking.nix      # NetworkManager, systemd-resolved (strict DoT), MAC randomization
│   ├── power.nix           # TLP, thermald, zramSwap, hibernation swap file
│   ├── security.nix        # Firewall, USBGuard, sudo-rs, 1Password, umask, kernel hardening, assertions
│   └── virtualisation.nix  # Rootless Podman (docker-compat), nix-ld
└── home/
    ├── claude-desktop.nix  # Claude Desktop repackaged from Anthropic's .deb (packages/sources.json)
    ├── dbt.nix             # dbt Fusion CLI/LSP (packages/sources.json) and project scaffolding helpers
    ├── flatpak.nix         # All Flatpak apps, Brave flags, and sandbox overrides
    ├── git.nix             # Git settings, repo-scoped .githooks, and 1Password SSH signing
    ├── rstudio.nix         # RStudio repackaged from Posit's .deb (packages/sources.json)
    ├── sandbox.nix         # Bubblewrap agent-sandbox and claude-sandbox wrappers + socat
    ├── security.nix        # KDE Klipper clipboard hardening (no disk persistence)
    ├── shell.nix           # Bash, Starship, atuin, fzf, direnv, zoxide, DOCKER_HOST
    ├── sidra.nix           # Sidra Apple Music client repackaged from upstream .deb (packages/sources.json)
    ├── terminal.nix        # Kitty configuration
    ├── theme.nix           # Declarative Dracula/Alucard day/night theming (KDE, Kitty, CLI, VS Code, Obsidian)
    └── zen-browser.nix     # Zen Browser repackaged from upstream release tarball (packages/sources.json)

WORKFLOWS.md                # NixOS-native development, sandboxing, and Podman workflows
docs/
└── dbt-setup.md            # dbt Fusion CLI/LSP setup
```

## Quick Start

> [!NOTE]
> This is a **personal reference configuration**, not a drop-in template. Before applying it to another machine, update machine- and identity-specific settings—including the LUKS device UUID (`configuration.nix` / `hardware-configuration.nix`), username (`rex`), Git signing key and email (`modules/home/git.nix`), and provision out-of-repo files locally (`/var/lib/secrets/restic-thinkpad-repo`, `/var/lib/secrets/restic-thinkpad-password`, and `/var/lib/usbguard/rules.conf`).

```bash
# Clone
git clone https://github.com/0xr3x/nixos-config.git ~/nixos-config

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

# Sandboxed AI agents & project services (see WORKFLOWS.md)
claude-sandbox        # Run Claude Code isolated to $PWD with ephemeral $HOME
agent-sandbox --offline <cmd>  # Run any CLI isolated to $PWD with no network
docker-compose up -d  # Start rootless Podman backing services for a project
```

## AI-Assisted Workflow

This system is maintained with AI coding agents (Claude Code, Antigravity, Copilot) using a human-gated declarative loop:

- **Shared agent instructions**: [AGENTS.md](AGENTS.md) is discovered automatically by Antigravity, GitHub Copilot, and other `AGENTS.md`-compatible tools; [CLAUDE.md](CLAUDE.md) imports it via `@AGENTS.md` alongside [.claude/settings.json](.claude/settings.json) (read-only command allowlist + credential path denies) and [.claude/commands/rebuild.md](.claude/commands/rebuild.md).
- **Safe validation & leak guards before touching the OS**: Agents edit `.nix` modules and verify evaluation with `nix flake check --no-build`. Local commits and pushes run [.githooks/pre-commit](.githooks/pre-commit) and [.githooks/pre-push](.githooks/pre-push) (via [.gitleaks.toml](.gitleaks.toml)), and CI enforces `nix flake check --no-build`, `statix`, `deadnix`, `shellcheck`, and `gitleaks` in [.github/workflows/check.yml](.github/workflows/check.yml).
- **Human privilege boundary**: Agents never get `sudo`—every change goes through `git diff` review, 1Password-signed commits, and interactive fingerprint/password authentication for `nh os switch`, with atomic NixOS bootloader generations as rollback.

## Maintenance

- **Garbage collection**: Weekly automatic `programs.nh.clean` (`--keep-since 30d --keep 5`) + weekly `nix.optimise`.
- **Updates**: Run `update` (`nh os switch --update`) manually or review the rolling weekly PR opened by [.github/workflows/weekly-update.yml](.github/workflows/weekly-update.yml) so `nvd` package diffs can be reviewed and `flake.lock` commits signed.
- **Vendor binaries**: `./bump-versions.sh` checks Anthropic, Posit, Zen Browser, Sidra, and dbt Fusion releases, verifies published SHA-256 digests, updates `packages/sources.json`, and checks the pinned `nix-flatpak` commit.

## License

MIT
