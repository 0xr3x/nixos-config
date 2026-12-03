{ inputs, ... }:

{
  # User-level Flatpak apps and permission overrides (system-wide apps are in modules/system/desktop.nix).
  imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

  services.flatpak.packages = [
    "com.brave.Browser"
  ];

  # KDE Plasma browser integration for the Chromium Flatpak
  services.flatpak.overrides.settings."org.chromium.Chromium"."Session Bus Policy"."org.kde.plasma.browser.integration" = "talk";
}
