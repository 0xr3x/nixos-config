{ config, pkgs, ... }:

let
  gitEmail = "133902786+0xr3x@users.noreply.github.com";

  # Public half of the signing key; the private half lives in 1Password
  # and is only ever reachable via its SSH agent.
  signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKuxYP9adFjxLE3vCvSpuxtL/1uEz/f14/CL0ymqMxCW";

  allowedSignersFile = "${config.xdg.configHome}/git/allowed_signers";
in
{
  # Trust our own key so `git log --show-signature` and `git verify-commit` can
  # verify local commits. Without this git signs fine but refuses to verify,
  # failing with "gpg.ssh.allowedSignersFile needs to be configured and exist".
  # The principal must match the commit's committer email, not a display name.
  xdg.configFile."git/allowed_signers".text = "${gitEmail} ${signingKey}\n";

  programs.git = {
    enable = true;

    settings = {
      user = {
        name = "0xr3x";
        email = gitEmail;
      };

      gpg.ssh.allowedSignersFile = allowedSignersFile;

      init = {
        defaultBranch = "main";
      };

      pull = {
        rebase = true;
      };

      fetch = {
        prune = true;
      };

      push = {
        autoSetupRemote = true;
      };

      transfer = {
        fsckObjects = true;
      };

      receive = {
        fsckObjects = true;
      };

      diff = {
        algorithm = "histogram";
      };
    };

    # Automatically enable this public repo's version-controlled pre-commit and
    # pre-push gitleaks hooks without affecting core.hooksPath in other repos.
    includes = [
      {
        condition = "gitdir:~/nixos-config/";
        contents.core.hooksPath = ".githooks";
      }
    ];

    signing = {
      format = "ssh";
      signer = "${pkgs._1password-gui}/bin/op-ssh-sign";
      key = signingKey;
      signByDefault = true;
    };

    settings.alias = {
      co = "checkout";
      br = "branch";
      st = "status -sb";
      cm = "commit -m";
      lg = "log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      side-by-side = true;
      line-numbers = true;
    };
  };
}
