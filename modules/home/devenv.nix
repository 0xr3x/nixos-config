{ config, pkgs, ... }:

let
  devEnvRepo = "${config.home.homeDirectory}/dev-env";
  dotenvxVersion = "2.38.2";

  devenvScript = pkgs.writeShellApplication {
    name = "devenv";
    runtimeInputs = [ pkgs.gnumake ];
    text = ''
      if [ ! -d "${devEnvRepo}" ]; then
        echo "Error: dev-env repository not found at ${devEnvRepo}" >&2
        echo "Clone it first: git clone git@github.com:0xr3x/devc.git ${devEnvRepo}" >&2
        exit 1
      fi

      ssh_agent_mode="auto"
      is_bg=0
      args=()
      for arg in "$@"; do
        case "$arg" in
          --no-ssh-agent)
            ssh_agent_mode="off"
            ;;
          --ssh-agent)
            ssh_agent_mode="on"
            ;;
          --bg)
            is_bg=1
            args+=("$arg")
            ;;
          *)
            args+=("$arg")
            ;;
        esac
      done

      if [ "$ssh_agent_mode" = "off" ] || { [ "$ssh_agent_mode" = "auto" ] && [ "$is_bg" -eq 1 ]; }; then
        unset SSH_AUTH_SOCK
      elif [ -z "''${SSH_AUTH_SOCK:-}" ] || [ ! -S "''${SSH_AUTH_SOCK:-}" ]; then
        # Ensure SSH agent env for container forwarding (some IDE terminals may not inherit sessionVariables)
        for sock in "$HOME/.1password/agent.sock" "$HOME/.1Password/agent.sock" "$HOME/.config/1Password/agent.sock"; do
          if [ -S "$sock" ]; then
            export SSH_AUTH_SOCK="$sock"
            break
          fi
        done
      fi

      exec make -f "${devEnvRepo}/Makefile" -- "''${args[@]}"
    '';
  };

  devenvAddKeyScript = pkgs.writeShellApplication {
    name = "devenv-add-key";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      repo_path="${devEnvRepo}"
      dotenvx_bin="$HOME/.local/node_modules/.bin/dotenvx"

      if [ ! -d "$repo_path" ]; then
        echo "Error: dev-env not set up yet. Run 'setup-devenv' first." >&2
        exit 1
      fi

      cd "$repo_path"

      if [ ! -f .env ]; then
        echo "Error: .env file not found. Run 'setup-devenv' first." >&2
        exit 1
      fi

      if [ ! -x "$dotenvx_bin" ]; then
        echo "Error: dotenvx not found at $dotenvx_bin. Run 'setup-devenv' first." >&2
        exit 1
      fi

      echo "Add API Keys to dev-env"
      echo "======================="
      echo ""
      echo "Current keys (encrypted):"
      if [ -f .env.keys ]; then
        if "$dotenvx_bin" get OPENROUTER_API_KEY >/dev/null 2>&1; then
          echo "✓ OPENROUTER_API_KEY: Set"
        else
          echo "✗ OPENROUTER_API_KEY: Empty"
        fi
        if "$dotenvx_bin" get CLAUDE_CODE_OAUTH_TOKEN >/dev/null 2>&1; then
          echo "✓ CLAUDE_CODE_OAUTH_TOKEN: Set"
        else
          echo "✗ CLAUDE_CODE_OAUTH_TOKEN: Empty"
        fi
      else
        echo "No encrypted keys yet"
      fi
      echo ""

      read -rsp "Enter OpenRouter API key (or press Enter to skip): " openrouter_key
      echo ""
      read -rsp "Enter Claude Code OAuth token (or press Enter to skip): " claude_token
      echo ""

      if [ -z "$openrouter_key" ] && [ -z "$claude_token" ]; then
        echo "No keys provided. Skipped."
        exit 0
      fi

      umask 077
      tmp_dir="$(mktemp -d "$repo_path/.env.tmp.XXXXXX")"
      trap 'rm -rf "''${tmp_dir:-}"; unset openrouter_key claude_token' EXIT

      cp .env "$tmp_dir/.env"
      if [ -f .env.keys ]; then
        cp .env.keys "$tmp_dir/.env.keys"
      fi

      update_key() {
        local key="$1"
        python3 -c '
      import pathlib, sys
      path = pathlib.Path(sys.argv[1])
      key = sys.argv[2]
      val = sys.stdin.read()
      sq = chr(39)
      if sq not in val and "\n" not in val:
          new_line = f"{key}={sq}{val}{sq}"
      else:
          escaped = val.replace("\\", "\\\\").replace("\"", "\\\"").replace("$", "\\$").replace("\n", "\\n")
          new_line = f"{key}=\"{escaped}\""
      lines = path.read_text(encoding="utf-8").splitlines()
      for i, line in enumerate(lines):
          if line.startswith(f"{key}="):
              lines[i] = new_line
              break
      else:
          lines.append(new_line)
      path.write_text("\n".join(lines) + "\n", encoding="utf-8")
      ' "$tmp_dir/.env" "$key"
      }

      updated_openrouter=0
      updated_claude=0
      if [ -n "$openrouter_key" ]; then
        printf '%s' "$openrouter_key" | update_key OPENROUTER_API_KEY
        updated_openrouter=1
      fi

      if [ -n "$claude_token" ]; then
        printf '%s' "$claude_token" | update_key CLAUDE_CODE_OAUTH_TOKEN
        updated_claude=1
      fi

      unset openrouter_key claude_token

      (cd "$tmp_dir" && "$dotenvx_bin" encrypt >/dev/null)
      if [ -f "$tmp_dir/.env.keys" ] && [ ! -f "$repo_path/.env.keys" ]; then
        mv -f "$tmp_dir/.env.keys" "$repo_path/.env.keys"
      fi
      mv -f "$tmp_dir/.env" "$repo_path/.env"

      if [ "$updated_openrouter" -eq 1 ]; then
        echo "✓ Updated OPENROUTER_API_KEY"
      fi
      if [ "$updated_claude" -eq 1 ]; then
        echo "✓ Updated CLAUDE_CODE_OAUTH_TOKEN"
      fi

      echo ""
      echo "Keep .env.keys safe (never commit .env.keys to git)."
    '';
  };

  setupDevenvScript = pkgs.writeShellApplication {
    name = "setup-devenv";
    runtimeInputs = [
      pkgs.git
      pkgs.gh
      pkgs.nodejs_22
      pkgs.systemd
    ];
    text = ''
      repo_path="${devEnvRepo}"
      dotenvx_bin="$HOME/.local/node_modules/.bin/dotenvx"

      if [ ! -d "$repo_path" ]; then
        echo "Cloning dev-env repository..."
        mkdir -p "$(dirname "$repo_path")"
        git clone git@github.com:0xr3x/devc.git "$repo_path"
      fi

      cd "$repo_path"

      command -v docker >/dev/null 2>&1 || { echo "Error: docker (podman compat) not found" >&2; exit 1; }

      if ! gh auth status >/dev/null 2>&1; then
        echo "GitHub CLI not authenticated. Run: gh auth login --web -p https" >&2
        exit 1
      fi

      if [ ! -f .env ]; then
        echo "Creating .env file..."
        git_name="$(git config --get user.name || true)"
        git_email="$(git config --get user.email || true)"
        user_uid="$(id -u)"
        user_gid="$(id -g)"
        timezone="$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"

        cat > .env <<EOF
USERNAME=developer
USER_UID=$user_uid
USER_GID=$user_gid
TIMEZONE=$timezone
GIT_DEFAULT_NAME=$git_name
GIT_DEFAULT_EMAIL=$git_email
OPENROUTER_API_KEY=
ANTHROPIC_API_KEY=
CLAUDE_CODE_OAUTH_TOKEN=
EOF
        echo "✓ Created .env file (timezone: $timezone)"
      fi

      if ! command -v dotenvx >/dev/null 2>&1 && [ ! -x "$dotenvx_bin" ]; then
        echo "Installing @dotenvx/dotenvx@${dotenvxVersion} to ~/.local..."
        npm install --ignore-scripts --prefix "$HOME/.local" "@dotenvx/dotenvx@${dotenvxVersion}"
      fi

      if [ ! -f .env.keys ]; then
        echo "Encrypting .env file..."
        "$dotenvx_bin" encrypt
        echo "Keep .env.keys safe (never commit .env.keys to git)."
      fi

      echo ""
      echo "✓ dev-env setup complete. Run 'devenv shell' inside any project directory."
    '';
  };
in
{
  home.packages = [
    pkgs.gnumake
    devenvScript
    devenvAddKeyScript
    setupDevenvScript
  ];

  programs.bash.shellAliases = {
    dev = "devenv shell";
    dev-status = "devenv status";
    dev-ps = "devenv ps";
  };

  home.sessionVariables = {
    DOCKER_HOST = "unix://$XDG_RUNTIME_DIR/podman/podman.sock";
  };
}
