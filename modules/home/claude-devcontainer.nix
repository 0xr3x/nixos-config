{ config, pkgs, ... }:

let
  repoPath = "${config.home.homeDirectory}/.claude-devcontainer";

  devcScript = pkgs.writeShellApplication {
    name = "devc";
    runtimeInputs = [ pkgs.bash ];
    text = ''
      if [ ! -d "${repoPath}" ]; then
        echo "Error: claude-code-devcontainer not found at ${repoPath}" >&2
        echo "Run 'setup-claude-devcontainer' first." >&2
        exit 1
      fi
      exec bash "${repoPath}/install.sh" "$@"
    '';
  };

  setupDevcScript = pkgs.writeShellApplication {
    name = "setup-claude-devcontainer";
    runtimeInputs = [
      pkgs.git
      pkgs.nodejs_22
    ];
    text = ''
      if [ ! -d "${repoPath}" ]; then
        echo "Cloning claude-code-devcontainer..."
        git clone https://github.com/trailofbits/claude-code-devcontainer "${repoPath}"
      else
        echo "Updating claude-code-devcontainer..."
        git -C "${repoPath}" pull --ff-only
      fi

      if ! command -v devcontainer >/dev/null 2>&1; then
        echo "Installing @devcontainers/cli..."
        npm install --prefix "$HOME/.local" @devcontainers/cli
      fi

      echo "Done! Use 'devc' to manage devcontainers."
    '';
  };
in
{
  home.packages = [
    devcScript
    setupDevcScript
  ];
}
