{ config, inputs, ... }:

{
  # User-level Flatpak apps and permission overrides (system-wide apps are in modules/system/desktop.nix).
  imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

  services.flatpak.update.auto.enable = true;

  services.flatpak.packages = [
    "com.brave.Browser"
  ];

  # Persistent browser profile directory for MCP browser automation
  services.flatpak.overrides.settings."com.brave.Browser".Context.filesystems = [
    "${config.home.homeDirectory}/mcp/browser-profile"
  ];

  # KDE Plasma browser integration for the Chromium Flatpak
  services.flatpak.overrides.settings."org.chromium.Chromium"."Session Bus Policy"."org.kde.plasma.browser.integration" = "talk";
}
