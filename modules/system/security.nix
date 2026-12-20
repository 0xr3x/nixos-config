{ config, pkgs, ... }:

{
  # Firewall (deny-by-default)
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 53317 ];
    allowedUDPPorts = [ 53317 ];
    logReversePathDrops = true;
    logRefusedConnections = true;
  };

  # USBGuard - protect against malicious USB devices
  services.usbguard = {
    enable = true;
    dbus.enable = true;
    implicitPolicyTarget = "block";
    rules = ''
      # Allow currently connected devices on first run
      # [redacted USBGuard rule]
      # [redacted USBGuard rule]
      
      # Built-in hardware
      # [redacted USBGuard rule]
      # [redacted USBGuard rule]
      # [redacted USBGuard rule]
      
      # Bluetooth controller
      # [redacted USBGuard rule]
      
      # Wireless mouse dongle
      # [redacted USBGuard rule]
      
      # Gaming Keyboard
      # [redacted USBGuard rule]
      
      # Xteink X4 / ESP32-C3 onboard USB serial (narrow PID — check `lsusb` if connect fails)
      # [redacted USBGuard rule]

      # USB-C external monitor (Fresco Logic FL7112 PD / billboard — `lsusb` when docked)
      # [redacted USBGuard rule]

      # Private devices
      # [redacted USBGuard rule]
      # [redacted USBGuard rule]
      # [redacted USBGuard rule]

      # YubiKey (OTP + FIDO2 + smart card); see lsusb — vendor 1050
      # [redacted USBGuard rule]

      # USB flash drive
      # [redacted USBGuard rule]

      # USB-C headset
      # [redacted USBGuard rule]
    '';
  };

  # 1Password
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "rex" ];
  };

  # SSH via 1Password agent
  programs.ssh.startAgent = false;
  programs.ssh.extraConfig = ''
    Host *
      IdentityAgent ~/.1password/agent.sock
  '';

  # Allow using 1password in zen browser
  environment.etc."1password/custom_allowed_browsers" = {
    text = ''
      zen
      zen-browser
    '';
    mode = "0755";
  };

  # Stricter default umask: PAM level + shell fallback for non-PAM shells (e.g. curl|bash)
  security.loginDefs.settings.UMASK = "077";
  environment.shellInit = "umask 077";

  # ARP spoofing protection
  boot.kernel.sysctl."net.ipv4.conf.all.arp_announce" = 2;
  boot.kernel.sysctl."net.ipv4.conf.all.arp_ignore" = 1;

  # Suppress OS info in login banner
  services.getty.greetingLine = "";
  environment.etc.issue.text = "";

  # Disable core dumps (can leak sensitive memory contents)
  systemd.coredump.enable = false;
  security.pam.loginLimits = [{
    domain = "*";
    type = "hard";
    item = "core";
    value = "0";
  }];

  # Firejail for WPS Office (no network access)
  programs.firejail.enable = true;

  environment.etc."firejail/wps.profile".text = ''
    net none
    private
    seccomp
    caps.drop all
  '';

  programs.firejail.wrappedBinaries = {
    wps = {
      executable = "${pkgs.wpsoffice}/bin/wps";
      profile = "/etc/firejail/wps.profile";
      desktop = "${pkgs.wpsoffice}/share/applications/wps-office-wps.desktop";
    };
    et = {
      executable = "${pkgs.wpsoffice}/bin/et";
      profile = "/etc/firejail/wps.profile";
      desktop = "${pkgs.wpsoffice}/share/applications/wps-office-et.desktop";
    };
    wpp = {
      executable = "${pkgs.wpsoffice}/bin/wpp";
      profile = "/etc/firejail/wps.profile";
      desktop = "${pkgs.wpsoffice}/share/applications/wps-office-wpp.desktop";
    };
    wpspdf = {
      executable = "${pkgs.wpsoffice}/bin/wpspdf";
      profile = "/etc/firejail/wps.profile";
      desktop = "${pkgs.wpsoffice}/share/applications/wps-office-pdf.desktop";
    };
    wpm = {
      executable = "${pkgs.wpsoffice}/bin/wpm";
      profile = "/etc/firejail/wps.profile";
    };
  };

  # Expose WPS icons and MIME definitions without installing unwrapped binaries or .desktop files
  environment.systemPackages = [
    (pkgs.runCommand "wpsoffice-assets" { } ''
      mkdir -p $out/share
      ln -s ${pkgs.wpsoffice}/share/icons $out/share/icons
      ln -s ${pkgs.wpsoffice}/share/mime $out/share/mime
    '')
  ];
}
