{ config, pkgs, ... }:

{
  # Podman (rootless, daemonless containers for security)
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;  # Alias docker -> podman
    defaultNetwork.settings.dns_enabled = true;
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };
  
  # Enable rootless containers
  virtualisation.containers.enable = true;
  
  # Configure subuid/subgid for rootless containers (do NOT add "podman" group,
  # which grants access to the rootful Podman socket and is root-equivalent).
  users.users.rex = {
    subUidRanges = [{ startUid = 100000; count = 65536; }];
    subGidRanges = [{ startGid = 100000; count = 65536; }];
  };

  # Declaratively enable the rootless Podman user socket (used by DOCKER_HOST)
  systemd.user.sockets.podman.wantedBy = [ "sockets.target" ];

  # Run unpatched dynamically-linked binaries (e.g. devcontainer tooling, npm/pip installed binaries)
  programs.nix-ld.enable = true;
}
