{ pkgs, ... }:

{
  # Display manager and Desktop Environment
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

  # Configure keymap
  services.xserver.xkb = {
    layout = "gb";
  };
  console.keyMap = "uk";

  # Wayland environment variables (with X11/XWayland fallbacks for X11-only Qt/SDL apps)
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    MOZ_ENABLE_WAYLAND = "1";
    QT_QPA_PLATFORM = "wayland;xcb";
    SDL_VIDEODRIVER = "wayland,x11";
    TERMINAL = "kitty";
  };

  # Flatpak (system-wide apps installed by nix-flatpak on rebuild; user-level apps live in modules/home/flatpak.nix)
  services.flatpak.enable = true;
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

  # OBS Studio (Plasma 6 Wayland uses PipeWire + xdg-desktop-portal-kde natively)
  programs.obs-studio.enable = true;

  # Firefox
  programs.firefox.enable = true;

  # Fonts & default fontconfig families
  fonts = {
    packages = with pkgs; [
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
    fontconfig.defaultFonts = {
      sansSerif = [ "Noto Sans" ];
      serif = [ "Noto Serif" ];
      monospace = [ "JetBrainsMono Nerd Font" "JetBrains Mono" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };
}
