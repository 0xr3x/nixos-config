# Development Workflows

This workstation uses a NixOS-native development setup: per-project toolchains via `flake.nix` and `nix-direnv`, two-layer Bubblewrap sandboxing for AI coding agents and untrusted commands, and rootless Podman for local databases and services.

## Quick Reference

| Layer | Tool | Purpose |
| :--- | :--- | :--- |
| Per-project toolchains | `flake.nix` + `nix-direnv` | Reproducible runtimes, compilers, and CLIs auto-loaded on `cd` |
| Outer agent sandbox | `agent-sandbox` / `claude-sandbox` | Isolates any CLI or agent (`claude`, `agy`, `npm`, `bash`) to `$PWD` with an ephemeral `$HOME` |
| Inner Claude sandbox | Claude Code `/sandbox` | Per-command Bubblewrap + `socat` filesystem and network filtering inside Claude Code |
| Stateful services | Rootless Podman (`docker-compose`) | Databases and backing services (PostgreSQL, Neo4j, Redis) over `DOCKER_HOST` |
| Hostile repos (optional) | `trailofbits/coop` | Hardware-virtualized Firecracker microVM isolation when kernel separation is needed |

## 1. Per-Project Toolchains (`flake.nix` + `nix-direnv`)

`direnv` and `nix-direnv` are enabled globally in [modules/home/shell.nix](modules/home/shell.nix). Define per-project toolchains in a project `flake.nix` and activate them with `.envrc` (this repo itself ships a `devShell` via `nix develop` containing `statix`, `deadnix`, `shellcheck`, `gitleaks`, `zizmor`, `age`, and `nixfmt`).

```bash
cd ~/Documents/my-project
echo "use flake" > .envrc
direnv allow
```

Minimal `flake.nix` example:

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          nodejs_22
          pnpm
          python312
          uv
        ];
      };
    };
}
```

`nix-direnv` caches the evaluated shell so entering the directory is instant and survives garbage collection. Immutable `/nix/store/...` entries on `PATH` from `nix-direnv` or `nix develop` carry through automatically into `agent-sandbox`.

## 2. Two-Layer AI Agent Sandboxing

Defined in [modules/home/sandbox.nix](modules/home/sandbox.nix), paired with `pkgs.bubblewrap` in [home.nix](home.nix).

### Layer 1 (Outer): `agent-sandbox` & `claude-sandbox`

`agent-sandbox` wraps a command in a Bubblewrap (`bwrap`) mount, PID, IPC, and UTS namespace scoped to `$PWD`:

```bash
cd ~/Documents/my-project

# Run Claude Code with ~/.claude + ~/.claude.json bound (ephemeral $HOME for everything else)
claude-sandbox

# Pass arguments through to Claude Code
claude-sandbox -- --model sonnet
claude-sandbox -p "Audit the authentication middleware"

# Offline audit of an untrusted repository (adds --unshare-net)
claude-sandbox --offline
agent-sandbox --offline bash

# Isolate other CLIs or package installs to $PWD
agent-sandbox agy
agent-sandbox npm install
agent-sandbox --ro ../shared-specs -- claude
```

Flags for `agent-sandbox`:
- `--offline`: unshares the network namespace (`--unshare-net`) and drops host resolver bindings.
- `--ro <path>`: read-only bind mount for an extra host path (repeatable).
- `--claude`: binds `~/.claude` and `~/.claude.json` so Claude Code stays authenticated without exposing the rest of `$HOME`.
- `-h, --help`: prints usage.

What the outer sandbox enforces:
- Ephemeral `$HOME` (`tmpfs`), hiding `~/.ssh`, `~/.1password`, `~/.config/agenix`, `~/.aws`, `~/.gnupg`, `~/.config/gh`, `~/.local/share/kwalletd`, browser profiles, and shell history.
- Project-scoped writes: only `$PWD` is mounted read-write, and the wrapper refuses to run from `/`, `$HOME`, or any parent of `$HOME`.
- No SSH agent or host sockets: runs with `--clearenv`, unsets `SSH_AUTH_SOCK`, and mounts a fresh `tmpfs` at `/run` (hiding `podman.sock`, D-Bus, and Wayland sockets).
- Deferred git-hook RCE protection: mounts `$PWD/.git/hooks` and `$PWD/.git/config` read-only so a compromised agent or build script cannot plant hooks or `core.fsmonitor` / `core.sshCommand` entries that run later on the host.
- Git author metadata without signing: mounts `~/.config/git/config` read-only while keeping the 1Password SSH agent unreachable, so commits are reviewed and signed from the host shell.
- Process isolation via `--unshare-pid`, `--unshare-ipc`, `--unshare-uts`, `--die-with-parent`, and `--new-session` (blocks `TIOCSTI` terminal injection).

### Layer 2 (Inner): Claude Code Native `/sandbox`

[modules/home/sandbox.nix](modules/home/sandbox.nix) installs `pkgs.socat` alongside `pkgs.bubblewrap` (in [home.nix](home.nix)), which are the two Linux dependencies for Claude Code's built-in `/sandbox` mode.

Running `/sandbox` inside a session adds per-command filesystem and domain-level network allowlists on Bash tool calls. The outer wrapper guarantees the Claude Code process and its children can never read host secrets in `$HOME` or mutate `.git/hooks`, while inner `/sandbox` restricts network egress and per-tool execution inside the session.

## 3. Rootless Podman for Project Services

Rootless Podman is configured in [modules/system/virtualisation.nix](modules/system/virtualisation.nix) (`dockerCompat = true`, `systemd.user.sockets.podman`), and [modules/home/shell.nix](modules/home/shell.nix) exports:

```bash
DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
```

Use `docker-compose` for stateful project dependencies such as PostgreSQL, Neo4j, or Redis:

```bash
docker-compose up -d
docker-compose ps
docker-compose logs -f
docker-compose down
```

Because the Podman socket lives under `$XDG_RUNTIME_DIR/podman/podman.sock` (inside `/run/user/$UID`), it is not exposed inside `agent-sandbox`. Start and manage compose services from the host shell. Weekly auto-prune is enabled in `virtualisation.nix`; for manual cleanup, run:

```bash
podman system prune -a --volumes
```

## 4. Kernel-Level Isolation for Hostile Repositories

Bubblewrap shares the host Linux kernel. For routine AI-assisted development and untrusted dependency builds, two-layer `bwrap` isolation is fast and avoids container image drift.

For actively hostile code where a kernel exploit is in scope (malware analysis or adversarial fuzzing), use a hardware-virtualized microVM such as [trailofbits/coop](https://github.com/trailofbits/coop) (Firecracker microVMs) rather than namespace-only sandboxing.

## Related Documentation

- [README.md](README.md): repository overview and common commands
- [SECURITY.md](SECURITY.md): threat model, trust boundaries, and verification checks
- [docs/dbt-setup.md](docs/dbt-setup.md): dbt Fusion CLI/LSP workflow
