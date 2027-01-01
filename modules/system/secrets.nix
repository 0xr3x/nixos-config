{ config, pkgs, inputs, ... }:

{
  # Decrypt secrets at activation time into root-only RAM (/run/agenix) using a
  # dedicated host age key (openssh is disabled, so there is no SSH host key).
  age.identityPaths = [ "/var/lib/agenix/host.key" ];

  age.secrets = {
    rex-password.file = ../../secrets/rex-password.age;
    restic-password.file = ../../secrets/restic-password.age;
  };

  # Declarative user credentials: prevent imperatively modifying /etc/passwd or /etc/shadow
  # outside NixOS activation. Root stays locked ("!") in modules/system/security.nix.
  users.mutableUsers = false;
  users.users.rex.hashedPasswordFile = config.age.secrets.rex-password.path;

  environment.systemPackages = [
    pkgs.age
    inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
