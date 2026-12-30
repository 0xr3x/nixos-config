{ pkgs, ... }:

let
  agentSandbox = pkgs.writeShellApplication {
    name = "agent-sandbox";
    runtimeInputs = [
      pkgs.bubblewrap
      pkgs.coreutils
    ];
    text = ''
      usage() {
        cat <<'EOF'
      Usage: agent-sandbox [OPTIONS] [--] <command> [args...]

      Run a CLI tool or AI coding agent inside a Bubblewrap (bwrap) sandbox
      isolated to the current project directory ($PWD).

      Options:
        --offline       Disable network access (--unshare-net)
        --ro <path>     Mount an extra host path read-only (repeatable)
        --claude        Bind ~/.claude and ~/.claude.json for Claude Code auth
        -h, --help      Show this help message

      Examples:
        agent-sandbox claude
        agent-sandbox --claude --offline -- claude
        agent-sandbox --ro ../shared-spec -- agy
        agent-sandbox --offline npm install
        agent-sandbox bash
      EOF
      }

      offline=0
      mount_claude=0
      ro_paths=()

      while [[ $# -gt 0 ]]; do
        case "$1" in
          --offline)
            offline=1
            shift
            ;;
          --claude)
            mount_claude=1
            shift
            ;;
          --ro)
            if [[ $# -lt 2 || -z "$2" ]]; then
              echo "Error: --ro requires a path argument." >&2
              exit 2
            fi
            ro_paths+=("$2")
            shift 2
            ;;
          --ro=*)
            ro_val="''${1#--ro=}"
            if [[ -z "$ro_val" ]]; then
              echo "Error: --ro requires a path argument." >&2
              exit 2
            fi
            ro_paths+=("$ro_val")
            shift
            ;;
          -h|--help)
            usage
            exit 0
            ;;
          --)
            shift
            break
            ;;
          -*)
            echo "Error: unknown option '$1'." >&2
            usage >&2
            exit 2
            ;;
          *)
            break
            ;;
        esac
      done

      if [[ $# -eq 0 ]]; then
        echo "Error: missing command to run inside the sandbox." >&2
        usage >&2
        exit 2
      fi

      if [[ -z "''${HOME:-}" ]]; then
        echo "Error: HOME is not set." >&2
        exit 1
      fi

      home_dir="$(realpath -e -- "$HOME")"
      work_dir="$(realpath -e -- "$PWD")"

      if [[ "$work_dir" == "/" || "$work_dir" == "$home_dir" || "$home_dir" == "$work_dir"/* ]]; then
        echo "Error: refusing to sandbox '$work_dir' (must be a project directory, not '/' or '\$HOME')." >&2
        exit 1
      fi

      user_name="''${USER:-$(id -un)}"

      # Build a clean PATH: preserve immutable /nix/store entries (e.g. nix-direnv / nix develop)
      # without leaking ambient $HOME or relative PATH entries.
      sandbox_path=""
      IFS=':' read -r -a host_path_entries <<< "''${PATH:-}"
      for entry in "''${host_path_entries[@]}"; do
        if [[ "$entry" == /nix/store/* && "$entry" != *"/../"* && "$entry" != *"/.." ]]; then
          sandbox_path="''${sandbox_path:+$sandbox_path:}$entry"
        fi
      done
      default_path="/etc/profiles/per-user/$user_name/bin:/run/current-system/sw/bin"
      sandbox_path="''${sandbox_path:+$sandbox_path:}$default_path"

      bwrap_args=(
        --unshare-pid
        --unshare-ipc
        --unshare-uts
        --die-with-parent
        --new-session
        --dev /dev
        --proc /proc
        --tmpfs /tmp
        --tmpfs /run
        --ro-bind /nix /nix
        --ro-bind /etc /etc
        --ro-bind /run/current-system /run/current-system
        --ro-bind-try /run/opengl-driver /run/opengl-driver
        --ro-bind-try /bin /bin
        --ro-bind-try /usr /usr
        --ro-bind-try /lib /lib
        --ro-bind-try /lib64 /lib64
        --tmpfs "$home_dir"
        --bind "$work_dir" "$work_dir"
        --chdir "$work_dir"
        # Git author identity only (no 1Password SSH agent socket or signing keys)
        --ro-bind-try "$home_dir/.config/git/config" "$home_dir/.config/git/config"
        # Protect against deferred host git-hook / git-config RCE in untrusted repos
        --ro-bind-try "$work_dir/.git/hooks" "$work_dir/.git/hooks"
        --ro-bind-try "$work_dir/.git/config" "$work_dir/.git/config"
        --clearenv
        --unsetenv SSH_AUTH_SOCK
        --setenv HOME "$home_dir"
        --setenv USER "$user_name"
        --setenv PATH "$sandbox_path"
        --setenv TERM "''${TERM:-xterm-256color}"
        --setenv LANG "''${LANG:-C.UTF-8}"
        --setenv TMPDIR /tmp
      )

      if [[ -n "''${COLORTERM:-}" ]]; then
        bwrap_args+=(--setenv COLORTERM "$COLORTERM")
      fi

      if [[ -r /etc/ssl/certs/ca-bundle.crt ]]; then
        bwrap_args+=(
          --setenv SSL_CERT_FILE /etc/ssl/certs/ca-bundle.crt
          --setenv NIX_SSL_CERT_FILE /etc/ssl/certs/ca-bundle.crt
        )
      fi

      if [[ "$offline" -eq 1 ]]; then
        bwrap_args+=(--unshare-net)
      else
        # Preserve systemd-resolved stub resolv.conf target when networked
        bwrap_args+=(--ro-bind-try /run/systemd/resolve /run/systemd/resolve)
      fi

      if [[ "$mount_claude" -eq 1 ]]; then
        if [[ ! -d "$home_dir/.claude" && ! -f "$home_dir/.claude.json" ]]; then
          echo "Note: $home_dir/.claude and $home_dir/.claude.json do not exist yet; run 'claude' once outside the sandbox if auth needs to persist." >&2
        fi
        bwrap_args+=(
          --bind-try "$home_dir/.claude" "$home_dir/.claude"
          --bind-try "$home_dir/.claude.json" "$home_dir/.claude.json"
        )
      fi

      if [[ ''${#ro_paths[@]} -gt 0 ]]; then
        for ro_path in "''${ro_paths[@]}"; do
          if ! resolved_ro="$(realpath -e -- "$ro_path")"; then
            echo "Error: --ro path does not exist: $ro_path" >&2
            exit 1
          fi
          bwrap_args+=(--ro-bind "$resolved_ro" "$resolved_ro")
        done
      fi

      exec bwrap "''${bwrap_args[@]}" -- "$@"
    '';
  };

  claudeSandbox = pkgs.writeShellApplication {
    name = "claude-sandbox";
    runtimeInputs = [ agentSandbox ];
    text = ''
      usage() {
        cat <<'EOF'
      Usage: claude-sandbox [SANDBOX OPTIONS] [--] [claude args...]

      Run Claude Code inside agent-sandbox with ~/.claude and ~/.claude.json bound.

      Sandbox options:
        --offline       Disable network access (--unshare-net)
        --ro <path>     Mount an extra host path read-only (repeatable)
        -h, --help      Show this help message

      Examples:
        claude-sandbox
        claude-sandbox --offline
        claude-sandbox --ro ../docs -- --model sonnet
        claude-sandbox -- -p "Summarize this repository"
      EOF
      }

      sandbox_args=(--claude)

      while [[ $# -gt 0 ]]; do
        case "$1" in
          --offline)
            sandbox_args+=(--offline)
            shift
            ;;
          --ro)
            if [[ $# -lt 2 || -z "$2" ]]; then
              echo "Error: --ro requires a path argument." >&2
              exit 2
            fi
            sandbox_args+=(--ro "$2")
            shift 2
            ;;
          --ro=*)
            ro_val="''${1#--ro=}"
            if [[ -z "$ro_val" ]]; then
              echo "Error: --ro requires a path argument." >&2
              exit 2
            fi
            sandbox_args+=(--ro "$ro_val")
            shift
            ;;
          -h|--help)
            usage
            exit 0
            ;;
          --)
            shift
            break
            ;;
          *)
            break
            ;;
        esac
      done

      exec agent-sandbox "''${sandbox_args[@]}" -- claude "$@"
    '';
  };
in
{
  # Outer Bubblewrap sandbox wrappers + socat (paired with bubblewrap in home.nix,
  # required by Claude Code's native Linux `/sandbox`).
  home.packages = [
    pkgs.socat
    agentSandbox
    claudeSandbox
  ];
}
