{ config, pkgs, ... }:

{
  # X11 and Desktop Environment
  services.xserver.enable = true;
  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;

  # Exclude unwanted KDE apps
  environment.plasma6.excludePackages = with pkgs.kdePackages; [
    konsole  # Using Kitty instead
  ];

  # Exclude X11 default apps
  services.xserver.excludePackages = with pkgs; [
    xterm
  ];

  # Touchpad gestures and settings
  services.libinput = {
    enable = true;
    touchpad = {
      tapping = true;
      naturalScrolling = true;
      clickMethod = "clickfinger";
    };
  };

  # Configure keymap
  services.xserver.xkb = {
    layout = "gb";
  };
  console.keyMap = "uk";

  # KDE packages
  environment.systemPackages = with pkgs; [
    # bluetooth support
    kdePackages.bluedevil
    kdePackages.bluez-qt
    kdePackages.plasma-pa
  ];

  # Wayland environment variables
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    MOZ_ENABLE_WAYLAND = "1";      # Firefox Wayland
    QT_QPA_PLATFORM = "wayland";
    SDL_VIDEODRIVER = "wayland";
    TERMINAL = "kitty";  # Set default terminal
  };

  # flatpak
  services.flatpak.enable = true;
  # System-wide Flatpak apps, installed by nix-flatpak on rebuild (user-level ones are in modules/home/flatpak.nix).
  # Removing a line uninstalls that app; apps installed by hand are left alone.
  services.flatpak.update.auto.enable = true;
  services.flatpak.packages = [
    "com.github.qarmin.czkawka"
    "com.nuclearplayer.Nuclear"
    "com.surfshark.Surfshark"
    "io.github.celluloid_player.Celluloid"
    "org.chromium.Chromium"
  ];
  xdg.portal.enable = true;
  # KDE implementation for portals (file dialog, screenshare, etc.). Chromium
  # and other Electron/Ozone apps rely on this behaving correctly on Plasma Wayland.
  xdg.portal.extraPortals = [ pkgs.kdePackages.xdg-desktop-portal-kde ];

  # AppImage runner (explicit `appimage-run` only; disable automatic binfmt execution)
  programs.appimage = {
    enable = true;
    binfmt = false;
  };

  # OBS Studio
  programs.obs-studio = {
    enable = true;
    plugins = with pkgs.obs-studio-plugins; [
      wlrobs  # Wayland screen capture
    ];
  };

  # Firefox
  programs.firefox.enable = true;

  # Fonts
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    fira-code
    fira-code-symbols
    jetbrains-mono
    nerd-fonts.fira-code
    nerd-fonts.jetbrains-mono
  ];
}
