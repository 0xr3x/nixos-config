{ config, pkgs, pkgs-stable, inputs, ... }:

{
  imports = [
    ./modules/home/terminal.nix
    ./modules/home/shell.nix
    ./modules/home/git.nix
    ./modules/home/devenv.nix
    ./modules/home/claude-devcontainer.nix
    ./modules/home/brave.nix
    ./modules/home/claude-desktop.nix
  ];

  programs.home-manager.enable = true;

  home.username = "rex";
  home.homeDirectory = "/home/rex";
  home.stateVersion = "25.11";
  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/.local/node_modules/.bin"  # npm install --prefix ~/.local (e.g. dotenvx)
    "/etc/nixos/scripts"
  ];

  home.sessionVariables = {
    NH_FLAKE = "/etc/nixos";
  };

  # autostart 1password
  xdg.configFile."autostart/1password.desktop".source = "${pkgs._1password-gui}/share/applications/1password.desktop";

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

    # Hardware wallets
    ledger-live-desktop
    trezor-suite
    pkgs-stable.trezorctl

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

    # Office
    wpsoffice

    # Notes
    obsidian

    # R and RStudio (rstudioWrapper puts R on RStudio's path; add R packages in the list)
    R
    # quarto is built with stable's pandoc: unstable's quarto patch asserts pandoc < 3.8 (unstable has 3.11), so eval
    # fails otherwise. Drop the override once nixpkgs fixes quarto. It makes rstudio build locally (not cached).
    (rstudioWrapper.override {
      rstudio = rstudio.override { quarto = quarto.override { pandoc = pkgs-stable.pandoc; }; };
      packages = with rPackages; [ ];
    })

    # CAD (Robust MCP Bridge workbench in ~/.local/share/FreeCAD/Mod/RobustMCPBridge)
    # pkgs-stable: unstable's binary cache is unreliable for this one, pin to 25.05 to avoid local builds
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
        inputs.zen-browser.packages.${pkgs.system}.default
        inputs.sidra.packages.${pkgs.system}.default
    ];
}
