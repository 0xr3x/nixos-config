{ config, ... }:

{
  # Environment variables (NH_FLAKE is set system-wide by programs.nh)
  home.sessionVariables = {
    SSH_AUTH_SOCK = "${config.home.homeDirectory}/.1password/agent.sock";
    # Rootless Podman socket (declared in modules/system/virtualisation.nix) for docker / docker-compose
    DOCKER_HOST = "unix://$XDG_RUNTIME_DIR/podman/podman.sock";
  };

  # Bash configuration (umask 077 is set globally in modules/system/security.nix)
  programs.bash = {
    enable = true;
    historyControl = [ "erasedups" "ignorespace" ];
    historyIgnore = [
      "*KEY=*"
      "*TOKEN=*"
      "*SECRET=*"
      "*PASSWORD=*"
      "*Authorization*"
      "export *"
    ];
    shellOptions = [ "histappend" "checkwinsize" "globstar" ];
    
    shellAliases = {
      ll = "ls -lah";
      ls = "eza";
      cat = "bat";
      grep = "rg";
      find = "fd";
      top = "btop";
      rebuild = "nh os switch";
      update = "nh os switch --update";
      cleanup = "nh clean all --keep 5";
      bat-check = "acpi -b";
      bright = "brightnessctl";
      cd = "z";  # use zoxide
    };
  };

  # Better shell prompt
  programs.starship = {
    enable = true;
    enableBashIntegration = true;
    settings = {
      add_newline = false;
      character = {
        success_symbol = "[➜](bold green)";
        error_symbol = "[➜](bold red)";
      };
      directory = {
        truncation_length = 3;
        truncate_to_repo = true;
      };
    };
  };

  programs.fzf = {
    enable = true;
    enableBashIntegration = true;
    defaultCommand = "fd --type f";  # use fd instead of find
    historyWidget.command = "";      # let atuin own Ctrl-R
  };

  # Auto-load project environments
  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    nix-direnv.enable = true;
  };

  # Smart directory jumping
  programs.zoxide = {
    enable = true;
    enableBashIntegration = true;
  };

  # Fuzzy, searchable local shell history (sync and update checks disabled)
  programs.atuin = {
    enable = true;
    enableBashIntegration = true;
    settings = {
      auto_sync = false;
      update_check = false;
      filter_mode_shell_up_key_binding = "directory";
      search_mode = "fuzzy";
      secrets_filter = true;
      history_filter = [
        "(?i)(api[_-]?key|token|secret|password|authorization:\\s*bearer)"
        "(?i)(^|\\s)(export\\s+)?[a-z0-9_]*(key|token|secret|password|passwd|auth)="
      ];
    };
  };

  # Better manpages (skip mandb cache regeneration on every rebuild)
  programs.man = {
    enable = true;
    generateCaches = false;
  };
}
