{ ... }:

{
  # Firewall: strictly deny-by-default on all interfaces (safe on untrusted public Wi-Fi).
  # LocalSend (TCP/UDP 53317) is intentionally not opened globally; scope it to trusted
  # interfaces via `networking.firewall.interfaces.<iface>` or open temporarily on demand.
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    logReversePathDrops = true;
    logRefusedConnections = true;
  };

  # USBGuard - protect against malicious USB devices.
  # Rules are intentionally kept out of this public repo and managed locally in
  # /var/lib/usbguard/rules.conf (`usbguard generate-policy`, `usbguard allow-device -p <id>`).
  services.usbguard = {
    enable = true;
    dbus.enable = true;
    implicitPolicyTarget = "block";
  };

  # 1Password
  # CLI (`op`) deliberately off: its setgid wrapper is what lets any program running as rex, scripts and AI agents
  # included, reach the vaults through the desktop app. Without it the app refuses the connection.
  programs._1password.enable = false;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "rex" ];
  };

  # Restrict SUID sudo execution to wheel members only
  security.sudo.execWheelOnly = true;

  # SSH via 1Password agent
  programs.ssh.startAgent = false;
  programs.ssh.extraConfig = ''
    Host *
      IdentityAgent ~/.1password/agent.sock
      ForwardAgent no
      HashKnownHosts yes
  '';

  # Allow using 1password in zen browser
  environment.etc."1password/custom_allowed_browsers" = {
    text = ''
      zen
      zen-browser
    '';
    mode = "0644";
  };

  # Stricter default umask: PAM level + shell fallback for non-PAM shells (e.g. curl|bash)
  security.loginDefs.settings.UMASK = "077";
  environment.shellInit = "umask 077";

  # Network & ARP hardening
  boot.kernel.sysctl."net.ipv4.conf.all.arp_announce" = 2;
  boot.kernel.sysctl."net.ipv4.conf.all.arp_ignore" = 1;
  boot.kernel.sysctl."net.ipv4.conf.all.accept_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.default.accept_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.all.secure_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.default.secure_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.all.send_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.default.send_redirects" = 0;
  boot.kernel.sysctl."net.ipv6.conf.all.accept_redirects" = 0;
  boot.kernel.sysctl."net.ipv6.conf.default.accept_redirects" = 0;
  boot.kernel.sysctl."net.ipv4.conf.all.accept_source_route" = 0;
  boot.kernel.sysctl."net.ipv4.conf.default.accept_source_route" = 0;
  boot.kernel.sysctl."net.ipv6.conf.all.accept_source_route" = 0;
  boot.kernel.sysctl."net.ipv6.conf.default.accept_source_route" = 0;
  boot.kernel.sysctl."net.ipv4.tcp_syncookies" = 1;
  boot.kernel.sysctl."net.ipv4.tcp_rfc1337" = 1;

  # Kernel hardening (ptrace isolation, hide kernel pointers/dmesg, lock down BPF/kexec/TTY)
  boot.kernel.sysctl."kernel.yama.ptrace_scope" = 1;
  boot.kernel.sysctl."kernel.kptr_restrict" = 2;
  boot.kernel.sysctl."kernel.dmesg_restrict" = 1;
  boot.kernel.sysctl."kernel.unprivileged_bpf_disabled" = 1;
  boot.kernel.sysctl."net.core.bpf_jit_harden" = 2;
  boot.kernel.sysctl."kernel.kexec_load_disabled" = 1;
  boot.kernel.sysctl."dev.tty.ldisc_autoload" = 0;
  boot.kernel.sysctl."fs.suid_dumpable" = 0;
  boot.kernel.sysctl."fs.protected_fifos" = 2;
  boot.kernel.sysctl."fs.protected_regular" = 2;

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
}
