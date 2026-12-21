{ config, inputs, ... }:

{
  # User-level Flatpak apps and permission overrides (system-wide apps are in modules/system/desktop.nix).
  imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

  services.flatpak.update.auto.enable = true;

  services.flatpak.packages = [
    "com.brave.Browser"
    "com.wps.Office"
  ];

  # Persistent browser profile directory for MCP browser automation
  services.flatpak.overrides.settings."com.brave.Browser".Context.filesystems = [
    "${config.home.homeDirectory}/mcp/browser-profile"
  ];

  # Sandbox WPS Office with Bubblewrap (no network, no broad $HOME or host access;
  # scoped to ~/Documents/wps so it cannot touch ~/Documents/dbt repos. KDE's XDG
  # file portal still allows opening individual files elsewhere on demand).
  services.flatpak.overrides.settings."com.wps.Office".Context = {
    shared = [ "!network" ];
    filesystems = [ "!host" "!home" "xdg-documents/wps:create" ];
  };

  # KDE Plasma browser integration for the Chromium Flatpak
  services.flatpak.overrides.settings."org.chromium.Chromium"."Session Bus Policy"."org.kde.plasma.browser.integration" = "talk";
}
