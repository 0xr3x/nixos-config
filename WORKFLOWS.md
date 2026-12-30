# Development Workflows

NixOS-native per-project development workflow: declarative toolchains via `flake.nix` + `nix-direnv`, lightweight Bubblewrap sandboxing for AI coding agents and untrusted commands, and rootless Podman for stateful services.

## Quick Reference

| Layer | Tool | Use Case |
|-------|------|----------|
| **Per-project toolchains** | `flake.nix` + `nix-direnv` | Reproducible language runtimes, compilers, and CLIs auto-loaded on `cd` |
| **Outer agent sandbox** | `agent-sandbox` / `claude-sandbox` | Isolates any CLI or AI agent (`claude`, `agy`, `npm`, `bash`) to `$PWD` with an ephemeral `$HOME` |
| **Inner Claude sandbox** | Claude Code `/sandbox` | Per-command Bubblewrap + `socat` filesystem & network restrictions inside Claude Code |
| **Stateful services** | Rootless Podman (`docker-compose`) | Databases and backing services (PostgreSQL, Neo4j, Redis) via `DOCKER_HOST` |
| **Hostile repos (optional)** | `trailofbits/coop` | Hardware-virtualized Firecracker microVM isolation when kernel-level separation is required |

---

## 1. Per-Project Toolchains (`flake.nix` + `nix-direnv`)

`direnv` and `nix-direnv` are enabled globally in `modules/home/shell.nix`. Instead of maintaining heavyweight devcontainers, define per-project toolchains in a project `flake.nix` and activate them automatically with `.envrc`.

### Quick Start

```bash
cd ~/Documents/my-project

# Create a minimal .envrc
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

- `nix-direnv` caches the evaluated devShell so entering the directory is instant and survives Nix garbage collection.
- Immutable `/nix/store/...` entries on `PATH` from `nix-direnv` / `nix develop` are automatically preserved inside `agent-sandbox`.

---

## 2. Two-Layer AI Agent Sandboxing

Defined in `modules/home/sandbox.nix` (paired with `pkgs.bubblewrap` in `home.nix`).

### Layer 1 (Outer): `agent-sandbox` & `claude-sandbox`

`agent-sandbox` wraps any command in a Bubblewrap (`bwrap`) mount/PID/IPC/UTS namespace scoped strictly to the current project directory (`$PWD`):

```bash
cd ~/Documents/my-project

# Run Claude Code with ~/.claude + ~/.claude.json bound (ephemeral $HOME for everything else)
claude-sandbox

# Pass arguments through to Claude Code
claude-sandbox -- --model sonnet
claude-sandbox -p "Audit the authentication middleware"

# Fully offline audit of an untrusted repository (adds --unshare-net)
claude-sandbox --offline
agent-sandbox --offline bash

# Isolate other CLIs or package installs to $PWD
agent-sandbox agy
agent-sandbox npm install
agent-sandbox --ro ../shared-specs -- claude
```

**Flags (`agent-sandbox`):**
- `--offline` — unshares the network namespace (`--unshare-net`) and omits host resolver bindings.
- `--ro <path>` — read-only bind mount for an extra host path (repeatable).
- `--claude` — binds `~/.claude` and `~/.claude.json` so Claude Code stays authenticated without exposing the rest of `$HOME`.
- `-h, --help` — show usage.

**What the outer sandbox enforces:**
- **Ephemeral `$HOME` (`tmpfs`)**: Completely hides `~/.ssh`, `~/.1password`, `~/.aws`, `~/.gnupg`, `~/.config/gh`, `~/.local/share/kwalletd`, browser profiles/cookies, and shell history.
- **Project-scoped writes**: Only `$PWD` is bind-mounted read-write. Refuses to run from `/`, `$HOME`, or any parent of `$HOME`.
- **No SSH agent or host sockets**: Runs with `--clearenv`, explicitly unsets `SSH_AUTH_SOCK`, and mounts a fresh `tmpfs` at `/run` (hiding `podman.sock`, D-Bus, and Wayland sockets).
- **Deferred git-hook RCE protection**: Mounts `$PWD/.git/hooks` and `$PWD/.git/config` read-only so a compromised agent or build script cannot plant hooks or `core.fsmonitor`/`core.sshCommand` entries that execute later on the host.
- **Git author identity without signing**: Mounts `~/.config/git/config` read-only (for author metadata), while keeping the 1Password SSH agent unreachable — review and sign commits from the host shell outside the sandbox.
- **Process isolation**: `--unshare-pid`, `--unshare-ipc`, `--unshare-uts`, `--die-with-parent`, and `--new-session` (prevents `TIOCSTI` terminal injection).

### Layer 2 (Inner): Claude Code Native `/sandbox`

`modules/home/sandbox.nix` installs `pkgs.socat` alongside `pkgs.bubblewrap` (in `home.nix`) — the two Linux dependencies required by Claude Code's built-in `/sandbox` mode.

Inside a Claude Code session, run `/sandbox` to enable per-command filesystem and domain-level network filtering on Bash tool invocations. Both layers complement each other:
- **Outer (`claude-sandbox`)** guarantees the Claude Code process itself and all child processes can never read host secrets in `$HOME` or mutate `.git/hooks`.
- **Inner (`/sandbox`)** adds fine-grained allowlist controls over network egress and per-tool execution inside the session.

---

## 3. Rootless Podman for Project Services

Rootless Podman is configured in `modules/system/virtualisation.nix` (`dockerCompat = true`, `systemd.user.sockets.podman`), and `modules/home/shell.nix` exports:

```bash
DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
```

Use `docker-compose` (installed in `home.nix`) for stateful project dependencies such as PostgreSQL, Neo4j, or Redis:

```bash
# Start backing services defined in the project's compose.yml / docker-compose.yml
docker-compose up -d

# Inspect logs and running containers
docker-compose ps
docker-compose logs -f

# Stop and remove containers
docker-compose down
```

Because the rootless Podman socket lives under `$XDG_RUNTIME_DIR/podman/podman.sock` (inside `/run/user/$UID`), it is **not** exposed inside `agent-sandbox` — start and manage compose services from your normal host shell.

### Cleanup

```bash
# Weekly auto-prune is enabled in modules/system/virtualisation.nix; manual prune:
podman system prune -a --volumes
```

---

## 4. Kernel-Level Isolation for Hostile Repositories

Bubblewrap shares the host Linux kernel (namespaces + mount isolation). For routine AI-assisted development and untrusted dependency builds, two-layer `bwrap` sandboxing is fast and avoids container image drift.

If you ever need to execute **actively hostile** code where a kernel exploit is in scope (e.g., malware analysis or adversarial smart-contract/compiler fuzzing), use a hardware-virtualized microVM such as [trailofbits/coop](https://github.com/trailofbits/coop) (Firecracker microVMs) rather than namespace-only sandboxing.

---

## Related Documentation

- **System & Home config**: `/home/rex/nixos-config/`
- **Sandbox module**: `modules/home/sandbox.nix`
- **dbt workflow**: `docs/dbt-setup.md`
