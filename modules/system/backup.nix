{ config, ... }:

let
  # Root-only secret paths kept out of this public repo and the world-readable /nix/store:
  # - resticPasswordFile is decrypted at boot into /run/agenix by agenix (modules/system/secrets.nix).
  # - resticRepoFile is provisioned locally on the host (chmod 0600, owned by root:root) until migrated to agenix.
  #
  # Why no LAN SMB mount here:
  # - Hardcoding an RFC1918 NAS IP exposes internal LAN topology in git and /nix/store.
  # - An automounted SMB share leaks NTLMv2 challenge/response hashes if a host on
  #   untrusted Wi-Fi claims the same private IP (SMB relay / offline cracking).
  # - Mounting the backup destination with uid=1000 lets any compromised user process
  #   delete or encrypt backups (ransomware blast radius).
  #
  # Instead, restic connects directly as root to a target stored in resticRepoFile, e.g.:
  #   sftp:backup@nas.tailnet.ts.net:/backups/workstation-restic   (with pinned SSH host key in /root/.ssh/known_hosts)
  #   rest:https://backup-user:token@nas.wg.internal:8000/workstation   (rest-server --append-only over WireGuard/Tailscale)
  resticRepoFile = "/var/lib/secrets/restic-workstation-repo";
  resticPasswordFile = config.age.secrets.restic-password.path;
in
{
  # Nightly encrypted, deduplicated backup of the home folder. Runs as root, so it can also read
  # files owned by container UIDs. Use the `restic-workstation` wrapper to list snapshots and restore.
  services.restic.backups.workstation = {
    paths = [ "/home/rex" ];
    repositoryFile = resticRepoFile;
    passwordFile = resticPasswordFile;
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
  };

  # Stay cleanly inert until both root-only secret files are provisioned on the host,
  # and restrict service privileges/resources beyond the default restic unit.
  systemd.services.restic-backups-workstation = {
    unitConfig.ConditionPathExists = [
      resticRepoFile
      resticPasswordFile
    ];
    serviceConfig = {
      Nice = 19;
      IOSchedulingClass = "idle";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
    };
  };
}
