# AGENTS.md

Guidance for AI coding agents (Antigravity, GitHub Copilot, Claude Code, Codex, etc.) working in this repository.

## What This Is

Personal NixOS configuration for a ThinkPad (`x86_64-linux`). Flake-based with Home Manager, hardened defaults, and a sandboxed NixOS-native development workflow.

## Key Commands

```bash
# Validate flake evaluation without switching
nix flake check --no-build
nix eval .#nixosConfigurations.thinkpad.config.system.build.toplevel.drvPath

# Build and apply (requires interactive sudo — always hand back to the user)
rebuild          # nh os switch
update           # nh os switch --update
cleanup          # nh clean all --keep 5

# After changing flake inputs in flake.nix:
nix flake lock && rebuild
```

Validation runs automatically in CI (`.github/workflows/check.yml`: `nix flake check --no-build`, `statix`, `deadnix`, `shellcheck`, `gitleaks`) and at `nixos-rebuild switch` time. Local commits and pushes in `~/nixos-config` also run `.githooks/pre-commit` and `.githooks/pre-push` (via `.gitleaks.toml`) to block leaked credentials, IPs, MACs, and personal emails before they ever reach GitHub — never pass `--no-verify` to bypass them. Note that Nix flakes only see git-tracked files, so stage any newly created `.nix` files with `git add` before evaluating or rebuilding.

`origin/main` is protected by a GitHub ruleset: all changes must go through a feature branch and pull request with signed commits and a passing `check` CI run (no direct pushes to `main`).

Note that `sudo` on this machine requires a fingerprint or password at an interactive terminal, so an agent must not run `rebuild` or `update`—always hand those steps back to the user after verifying flake evaluation.

## Architecture

**Flake entry point**: `flake.nix` defines a single NixOS configuration (`thinkpad`) using `nixpkgs-unstable` + `home-manager`. Inputs include a `nixpkgs-stable` pin (for packages needing stable builds like `freecad`, `foundry`, or `openshot-qt`) and personal audited flake forks (`zen-browser`, `sidra`, `dbt-fusion`).

**Two-layer module split**:
- `modules/system/*.nix` — NixOS system-level config (imported by `configuration.nix`)
- `modules/home/*.nix` — Home Manager user-level config (imported by `home.nix`)

This separation matters: system modules use `{ config, pkgs, ... }` and configure services/boot/networking. Home modules configure user programs and dotfiles.

**Security model** (central design concern; see `SECURITY.md`):
- `nftables` deny-by-default firewall (`forward` drops by default, global LocalSend port `53317` closed, Avahi mDNS disabled); USBGuard blocks unknown USB devices (rules managed locally in `/var/lib/usbguard/rules.conf`, kept out of this public repo)
- Hardened Flatpak sandboxes (`nix-flatpak` pinned to reviewed upstream `main` with `writeMode = "replace"`, `pruneUnmanagedOverrides = true`, `uninstallUnused = true`): WPS Office with `!network` and restricted filesystem overrides, plus tightened filesystem sandboxes for Zoom, Teams (`teams_for_linux`), Nuclear, and Surfshark (`modules/home/flatpak.nix`)
- Rootless Podman (`docker`-compat, `systemd.user.sockets.podman`, no rootful `podman`/`docker` group, `DOCKER_HOST` in `shell.nix`) (`virtualisation.nix`)
- 1Password SSH agent (no raw SSH keys on disk), commit signing via `op-ssh-sign` (`git.nix`), and 1Password CLI disabled (`programs._1password.enable = false` in `security.nix`); `.claude/settings.json` enforces a narrowed read-only allowlist and 28 sensitive paths denied across `Read`, `Grep`, and `Glob`
- Repo-scoped `.githooks/pre-commit` & `.githooks/pre-push` and CI `gitleaks` scanning (`.gitleaks.toml`) block leaked secrets, IPs, MACs, and personal emails; CI linters/scanners are pinned via `--inputs-from .`
- `security.sudo-rs` (`execWheelOnly`, `wheelNeedsPassword`), `boot.loader.systemd-boot.editor = false`, locked root password, strict `umask 077`, kernel/network hardening sysctls & module blacklists, VT-d IOMMU, and NixOS security `assertions` (`security.nix`, `configuration.nix`)
- Strict `DNSOverTLS = "yes"`, opt-in `captive-portal-dns` helper, dynamic hotspot `ip_forward`, LLMNR disabled, WiFi MAC randomization, IPv6 privacy extensions (`networking.nix`)
- `nix.settings.trusted-users = [ "root" ]` and `nix.settings.allowed-users = [ "@wheel" ]` (`configuration.nix`)
- Nightly encrypted `restic` backups via root-only `repositoryFile` (`/var/lib/secrets/restic-thinkpad-repo`) with systemd service hardening (`backup.nix`)

**Development environments** (see `WORKFLOWS.md`):
- Per-project toolchains via `flake.nix` + `nix-direnv` (`modules/home/shell.nix`).
- Two-layer Bubblewrap sandboxing: outer `agent-sandbox` / `claude-sandbox` wrappers (`modules/home/sandbox.nix`) with ephemeral `$HOME`, read-only `.git/hooks` & `.git/config`, and no SSH agent, plus `pkgs.socat` + `pkgs.bubblewrap` for Claude Code's native `/sandbox`.
- Rootless Podman (`docker-compose` via `DOCKER_HOST` in `modules/home/shell.nix`) for stateful project services.

## Conventions

- Commit messages use conventional format: `feat:`, `fix:`, `security:`, `refactor:`, `power:`, `chore:`, `docs:`
- `hardware-configuration.nix` is tracked in git so the flake evaluates directly from `~/nixos-config`
- Shell aliases redefine common tools: `ls`→`eza`, `cat`→`bat`, `grep`→`rg`, `find`→`fd`, `cd`→`z` (zoxide)
- The flake hostname is `thinkpad`; the system user is `rex`

## AI Tooling & MCP

`claude-code` and `antigravity-cli` (`agy`) are installed declaratively via `home.packages` in `home.nix` and track `nixpkgs` — there is no pinned version or hash to bump, and running `update` (`nh os switch --update`) keeps them current. Do not install either via `curl | bash`; that shadows the Nix-managed binary with an unmanaged one in `~/.local/bin`.

No MCP servers are registered globally, deliberately. `freecad-mcp` (`~/.local/bin/freecad-mcp`, installed as a `uv` tool) connects to a **running FreeCAD instance**, so registering it at user scope would make it fail to start on every unrelated session. Register it only while doing CAD work:

```bash
freecad-mcp --check                                  # confirm FreeCAD reachable
claude mcp add freecad -- freecad-mcp --transport stdio
claude mcp remove freecad                            # when done
```

## Vendor-Downloaded Packages & Forks

Some apps aren't in `nixpkgs` and are repackaged from vendor `.deb` files with pinned version + hash: `modules/home/claude-desktop.nix` and `modules/home/rstudio.nix`. `nix flake update` does not touch these.

Run `./bump-versions.sh --check` to see what is outdated, and `./bump-versions.sh` to update them in place (Claude Desktop's download is verified against the checksum in Anthropic's apt index). Then review `git diff` and hand `rebuild` back to the user. To add another such package, add a function to the script.

`./bump-versions.sh` also syncs the `0xr3x/*` forks (`zen-browser-flake`, `sidra`, `dbt-fusion-nix`, `devc`) with their upstreams, but only after scanning the incoming diff and re-verifying pinned binary hashes. It pushes to GitHub, so run it with the user's go-ahead; syncing `sidra` needs `gh auth refresh -s workflow` (its upstream edits CI workflows).
