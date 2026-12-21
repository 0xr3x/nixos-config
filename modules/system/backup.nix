{ pkgs, ... }:

let
  nasMount = "/mnt/nas/shared";

  # Root-only files created by hand, kept out of this public repo and the world-readable Nix store.
  nasCredentials = "/var/lib/secrets/nas-smb-credentials"; # username=... / password=... lines
  resticPassword = "/var/lib/secrets/restic-thinkpad-password";
in
{
  # NAS share: encrypted SMB3, mounted on first access and dropped again when idle
  fileSystems.${nasMount} = {
    device = "//192.168.40.127/shared";
    fsType = "cifs";
    options = [
      "credentials=${nasCredentials}"
      "vers=3.1.1"
      "seal"
      "uid=1000" # rex
      "gid=100" # users
      "file_mode=0600"
      "dir_mode=0700"
      "noauto"
      "_netdev"
      "x-systemd.automount"
      "x-systemd.idle-timeout=600"
      "x-systemd.mount-timeout=10s"
    ];
  };

  # Nightly encrypted, deduplicated backup of the home folder. Runs as root, so it can also read
  # files owned by container UIDs. Use the `restic-thinkpad` wrapper to list snapshots and restore.
  services.restic.backups.thinkpad = {
    paths = [ "/home/rex" ];
    repository = "${nasMount}/backups/thinkpad-restic";
    passwordFile = resticPassword;
    initialize = true;

    exclude = [
      "/home/rex/.cache"
      "/home/rex/.npm"
      "/home/rex/.local/share/Trash"
      "/home/rex/.local/share/baloo" # KDE file search index
      "/home/rex/.local/share/containers"
      "/home/rex/.local/share/flatpak" # installed apps; their data in ~/.var is kept
      "/home/rex/.var/app/*/cache" # Flatpak app/browser caches (Brave, Chromium, etc.)
      "/home/rex/core.[0-9]*" # crash dumps
      "node_modules"
      ".venv"
    ];
    # Skips folders tagged with CACHEDIR.TAG, which is how Cargo marks its `target` folders. Excluding
    # every folder named "target" could drop real data.
    extraBackupArgs = [ "--exclude-caches" ];

    timerConfig = {
      OnCalendar = "daily";
      Persistent = true; # catch up after the laptop was off or asleep
      RandomizedDelaySec = "15m";
    };

    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 5"
      "--keep-monthly 12"
    ];

    # Second guard after RequiresMountsFor: refuse to write to a plain local folder
    backupPrepareCommand = ''
      if ! ${pkgs.util-linux}/bin/findmnt --types cifs --mountpoint ${nasMount} > /dev/null; then
        echo "NAS is not mounted at ${nasMount}, skipping backup" >&2
        exit 1
      fi
    '';
  };

  # Require the real CIFS .mount unit explicitly: RequiresMountsFor only waits for the
  # .automount unit, so when idle findmnt --types cifs would fail before anything triggers
  # the mount. Away from home the mount times out in 10s and the backup never starts.
  systemd.services.restic-backups-thinkpad = {
    requires = [ "mnt-nas-shared.mount" ];
    after = [ "mnt-nas-shared.mount" ];
    serviceConfig = {
      Nice = 19;
      IOSchedulingClass = "idle";
    };
  };
}
