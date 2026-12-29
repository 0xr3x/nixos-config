{ config, pkgs, ... }:

let
  repoPath = "${config.home.homeDirectory}/.claude-devcontainer";
  repoUrl = "https://github.com/trailofbits/claude-code-devcontainer";
  pinnedRev = "3332d8364c60625d9ede1d753ae96c26d5527c0a";
  devcontainersCliVersion = "0.93.0";

  devcScript = pkgs.writeShellApplication {
    name = "devc";
    runtimeInputs = [
      pkgs.bash
      pkgs.git
    ];
    text = ''
      if [ ! -d "${repoPath}" ]; then
        echo "Error: claude-code-devcontainer not found at ${repoPath}" >&2
        echo "Run 'setup-claude-devcontainer' first." >&2
        exit 1
      fi
      head_rev="$(git -C "${repoPath}" rev-parse HEAD 2>/dev/null || true)"
      if [ "$head_rev" != "${pinnedRev}" ]; then
        echo "Error: ${repoPath} is at '$head_rev', expected pinned commit ${pinnedRev}." >&2
        echo "Run 'setup-claude-devcontainer' to sync to the pinned commit." >&2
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
        git clone --no-checkout "${repoUrl}" "${repoPath}"
      else
        echo "Fetching claude-code-devcontainer..."
        git -C "${repoPath}" fetch --quiet origin "${pinnedRev}" || git -C "${repoPath}" fetch --quiet origin
      fi
      git -C "${repoPath}" checkout --detach "${pinnedRev}"

      if ! command -v devcontainer >/dev/null 2>&1; then
        echo "Installing @devcontainers/cli@${devcontainersCliVersion}..."
        npm install --ignore-scripts --prefix "$HOME/.local" "@devcontainers/cli@${devcontainersCliVersion}"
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
