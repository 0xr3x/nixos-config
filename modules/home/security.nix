{ pkgs, lib, ... }:

{
  # Harden KDE Plasma Klipper (clipboard manager) so copied secrets/passwords are
  # never persisted to disk across sessions and password managers (e.g. 1Password)
  # can auto-clear the clipboard. Written via kwriteconfig6 rather than
  # xdg.configFile so Plasma can keep mutating klipperrc.
  home.activation.hardenKdeClipboard = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key KeepClipboardContents false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key NoEmptyClipboard false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key MaxClipItems 1
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key SaveSelection false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key SaveImages false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file klipperrc --group General --key SyncClipboards false
  '';
}
