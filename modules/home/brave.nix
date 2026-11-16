{ ... }:

{
  # brave was removed from nixpkgs on 2026-11-03 (no maintainers for security issues), so Brave comes from
  # Flathub, which tracks upstream releases. Install once with:
  #   flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  #   flatpak install --user flathub com.brave.Browser
  # (services.flatpak is enabled in modules/system/desktop.nix.)
  #
  # Brave runs through XWayland. Native Wayland aborts at launch on Vulkan ("--ozone-platform=wayland is not
  # compatible with Vulkan"), which also breaks Playwright/patchright launches. The Flathub wrapper reads
  # brave-flags.conf from its per-app config dir, one flag per line.
  home.file.".var/app/com.brave.Browser/config/brave-flags.conf".text = ''
    --ozone-platform=x11
    --disable-dev-shm-usage
  '';
}
