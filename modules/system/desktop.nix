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

  # Enable Flatpak daemon (all Flatpak apps and overrides are declared in modules/home/flatpak.nix)
  services.flatpak.enable = true;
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

  # DroidCam client: iPhone/Android as a webcam over Wi-Fi (the client dials out
  # to the phone on :4747, so no firewall change). Adds v4l2loopback + snd-aloop.
  programs.droidcam.enable = true;
  # exclusive_caps=1 so Chromium/Electron apps (Meet, Teams, Zoom web) list the device
  boot.extraModprobeConfig = ''
    options v4l2loopback exclusive_caps=1 card_label="DroidCam"
  '';
  # usbmuxd: lets `droidcam-cli ios 4747` reach the iPhone over USB (lower
  # latency than Wi-Fi). The iPhone must also be allowed in USBGuard's local
  # rules (`usbguard allow-device -p <id>`), which stay out of this repo.
  services.usbmuxd.enable = true;

  # DroidCam phone mic (`droidcam-cli -a`): the client plays S16LE mono 16 kHz into
  # snd-aloop's hw:Loopback,0,0, which comes out on hw:Loopback,1,0. Keep
  # WirePlumber off the loopback card (its default profile grabs hw:Loopback,0,0 and
  # leaves the client "Device or resource busy"), and expose the far end as a mic.
  services.pipewire.wireplumber.extraConfig."51-droidcam-loopback" = {
    "monitor.alsa.rules" = [
      {
        matches = [ { "device.name" = "alsa_card.platform-snd_aloop.0"; } ];
        actions.update-props."device.disabled" = true;
      }
    ];
  };
  services.pipewire.extraConfig.pipewire."51-droidcam-mic" = {
    "context.objects" = [
      {
        factory = "adapter";
        args = {
          "factory.name" = "api.alsa.pcm.source";
          "node.name" = "droidcam-mic";
          "node.description" = "DroidCam Mic";
          "media.class" = "Audio/Source";
          "api.alsa.path" = "hw:Loopback,1,0";
          "audio.format" = "S16LE";
          "audio.rate" = 16000;
          "audio.channels" = 1;
          "audio.position" = [ "MONO" ];
          # Don't hold the device while unused, so the client can (re)open it
          "node.pause-on-idle" = true;
          "session.suspend-timeout-seconds" = 1;
        };
      }
    ];
  };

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
