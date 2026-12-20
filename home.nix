{ config, pkgs, pkgs-stable, inputs, ... }:

{
  imports = [
    ./modules/home/terminal.nix
    ./modules/home/shell.nix
    ./modules/home/git.nix
    ./modules/home/devenv.nix
    ./modules/home/claude-devcontainer.nix
    ./modules/home/brave.nix
    ./modules/home/flatpak.nix
    ./modules/home/claude-desktop.nix
    ./modules/home/rstudio.nix
  ];

  programs.home-manager.enable = true;

  home.username = "rex";
  home.homeDirectory = "/home/rex";
  home.stateVersion = "25.11";
  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/.local/node_modules/.bin"  # npm install --prefix ~/.local (e.g. dotenvx)
  ];

  # autostart 1password in the background, so the SSH agent (git signing, push) is there after login.
  # Written out here rather than linked from the package: 1Password renamed its desktop file, which silently left a
  # dangling link. The binary path is the one programs._1password-gui (modules/system/security.nix) installs.
  xdg.configFile."autostart/1password.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=1Password
    Exec=/run/current-system/sw/bin/1password --silent
    Icon=1password
    Terminal=false
  '';

  # btop ships Terminal=true; Plasma defaults to konsole, which we exclude — launch via kitty.
  xdg.desktopEntries.btop = {
    name = "btop++";
    genericName = "System Monitor";
    exec = "kitty -e btop";
    icon = "btop";
    terminal = false;
    categories = [ "System" "Monitor" ];
  };

  home.packages = (with pkgs; [
    # Communication
    telegram-desktop
    localsend

    # Private devices
    # [redacted]
    # [redacted]
    # [redacted]

    # YubiKey (CLI: ykman; GUI: ykman-gui)
    yubikey-manager

    # KDE apps
    kdePackages.kate
    kdePackages.kdialog

    # Development tools
    nodejs_22
    pnpm
    uv
    # pkgs-stable: unstable foundry 1.8.6 fails to build (aws-lc-sys wants a system AWS-LC) and isn't cached
    pkgs-stable.foundry
    gh       # GitHub CLI
    lazygit     # TUI for git
    docker-compose
    mongodb-compass # MongoDB GUI
    openssl
    zed-editor
    vscode      # VS Code, for the dbt VS Code extension's Fusion-powered IDE features
    nil         # Nix language server
    nixd        # Nix language server; Zed's Nix extension tries both nixd and nil on PATH
    claude-code # AI coding assistant; tracks nixpkgs, no manual version pin

    # dbt Fusion (CLI + LSP) — provided by the dbt-fusion overlay (flake.nix),
    # a personal fork of rfaulhaber/dbt-fusion-nix; not a curl-installed
    # binary, so it stays reproducible and doesn't shadow itself on $PATH
    dbt
    dbt-lsp

    # Office (WPS Office is installed via Firejail wrappers in modules/system/security.nix)
    poppler-utils # CLI PDF tools: pdftotext, pdftoppm, pdfinfo, pdfunite, pdfseparate

    # Notes
    obsidian

    # R (RStudio comes from modules/home/rstudio.nix and uses this R)
    R

    # CAD (Robust MCP Bridge workbench in ~/.local/share/FreeCAD/Mod/RobustMCPBridge)
    # pkgs-stable: unstable's binary cache is unreliable for this one, pin to stable to avoid local builds
    pkgs-stable.freecad

    # Media
    mpv         # Best video player
    yt-dlp      # YouTube / stream downloader
    # pkgs-stable: unstable's libopenshot fails to build against the new abseil/protobuf (absl::weak_ordering errors)
    pkgs-stable.openshot-qt # Video editor
    flameshot   # Better screenshots

    # Torrents
    transmission_4-gtk

    # Battery monitoring tools
    brightnessctl
    acpi
    powertop

    # System monitoring
    btop
    dust        # Better du
    duf         # Better df
    procs       # Better ps
    
    # Sandboxing
    bubblewrap

    # CLI utilities
    ripgrep
    fd
    eza
    bat
    jq      # JSON processor
    yq-go   # YAML processor
    httpie  # better curl for APIs
    nh      # nix-helper: better nixos-rebuild
    nvd     # nix version diff
    ncdu    # Interactive disk usage

    ]) ++ [
        inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
        inputs.sidra.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
}
