{ inputs, ... }:

{
  # All declarative Flatpak apps and sandbox overrides live here (the Flatpak daemon is enabled in desktop.nix).
  imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

  services.flatpak.update.auto.enable = true;
  # Enforce Nix as authoritative over Flatpak overrides so stale or manual
  # (e.g. Flatseal) overrides cannot silently weaken hardened sandboxes.
  services.flatpak.overrides.writeMode = "replace";
  services.flatpak.overrides.pruneUnmanagedOverrides = true;
  # Prune old Flatpak runtimes automatically after weekly updates.
  services.flatpak.uninstallUnused = true;
  # Back off exponentially on failure to avoid infinite 60s retry wakeups when offline.
  services.flatpak.restartOnFailure.exponentialBackoff.enable = true;

  services.flatpak.packages = [
    "com.brave.Browser"
    "com.github.qarmin.czkawka"
    "com.nuclearplayer.Nuclear"
    "com.surfshark.Surfshark"
    "com.wps.Office"
    "io.github.celluloid_player.Celluloid"
    "org.chromium.Chromium"
    # Video calls / interviews. Both ship devices=all, so they see the DroidCam
    # virtual camera. Microsoft has no Linux Teams client: teams_for_linux is a
    # community wrapper around Teams web.
    "us.zoom.Zoom"
    "com.github.IsmaelMartinez.teams_for_linux"
  ];

  # Brave runs through XWayland: native Wayland aborts on Vulkan ("--ozone-platform=wayland is not
  # compatible with Vulkan").
  home.file.".var/app/com.brave.Browser/config/brave-flags.conf".text = ''
    --ozone-platform=x11
    --disable-dev-shm-usage
  '';

  # Sandbox WPS Office with Bubblewrap (no network, no broad $HOME or host access;
  # scoped to ~/Documents/wps so it cannot touch ~/Documents/dbt repos. KDE's XDG
  # file portal still allows opening individual files elsewhere on demand).
  services.flatpak.overrides.settings."com.wps.Office".Context = {
    shared = [ "!network" ];
    filesystems = [ "!host" "!home" "xdg-documents/wps:create" ];
  };

  # Tighten filesystem sandboxes for proprietary / Electron Flatpaks while keeping
  # camera, microphone, PipeWire, and portal-mediated file access intact.
  services.flatpak.overrides.settings."us.zoom.Zoom".Context.filesystems = [
    "!host"
    "!home"
    "xdg-download"
  ];
  services.flatpak.overrides.settings."com.github.IsmaelMartinez.teams_for_linux".Context.filesystems = [
    "!host"
    "!home"
    "xdg-download"
  ];
  services.flatpak.overrides.settings."com.nuclearplayer.Nuclear".Context.filesystems = [
    "!host"
    "!home"
    "xdg-music:ro"
  ];
  services.flatpak.overrides.settings."com.surfshark.Surfshark".Context.filesystems = [
    "!host"
    "!home"
  ];

  # KDE Plasma browser integration for the Chromium Flatpak
  services.flatpak.overrides.settings."org.chromium.Chromium"."Session Bus Policy"."org.kde.plasma.browser.integration" = "talk";
}
