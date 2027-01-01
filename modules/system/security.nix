{ config, lib, pkgs, ... }:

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

  # Memory-safe Rust sudo implementation (shares /etc/pam.d/sudo with hardware.nix's fprintd rule)
  security.sudo.enable = false;
  security.sudo-rs = {
    enable = true;
    execWheelOnly = true;
    wheelNeedsPassword = true;
    extraConfig = ''
      Defaults timestamp_timeout=2
      Defaults passwd_timeout=1
    '';
  };

  # Lock direct root password login and restrict su to wheel members
  users.users.root.hashedPassword = "!";
  security.pam.services.su.requireWheel = true;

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

  # AppArmor Mandatory Access Control (activates apparmor LSM alongside landlock/yama/bpf
  # for nixpkgs daemons that ship profiles; keep killUnconfinedConfinables = false so
  # unconfined desktop apps continue to run normally).
  security.apparmor = {
    enable = true;
    killUnconfinedConfinables = false;
  };

  # Harden /boot (EFI System Partition) mount flags alongside hardware-configuration.nix's fmask/dmask=0077
  fileSystems."/boot".options = [ "noexec" "nosuid" "nodev" ];

  # Stricter default umask + login brute-force delay (scoped to login; avoids adding latency to sudo fprintd)
  security.loginDefs.settings = {
    UMASK = "077";
    FAIL_DELAY = "4";
  };
  environment.shellInit = "umask 077";

  # Blacklist unused legacy network protocols, obsolete filesystems, and DMA-capable FireWire buses
  boot.blacklistedKernelModules = [
    "dccp"
    "sctp"
    "rds"
    "tipc"
    "firewire-core"
    "firewire-ohci"
    "cramfs"
    "freevxfs"
    "jffs2"
    "hfs"
    "hfsplus"
    "udf"
  ];

  # Disable automatic conntrack protocol helpers
  boot.extraModprobeConfig = ''
    options nf_conntrack nf_conntrack_helper=0
  '';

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
  # Loose reverse-path filtering (2) keeps VPN and rootless Podman working while dropping spoofed packets
  boot.kernel.sysctl."net.ipv4.conf.all.rp_filter" = 2;
  boot.kernel.sysctl."net.ipv4.conf.default.rp_filter" = 2;
  boot.kernel.sysctl."net.ipv4.conf.all.log_martians" = 1;
  boot.kernel.sysctl."net.ipv4.conf.default.log_martians" = 1;
  boot.kernel.sysctl."net.ipv4.icmp_echo_ignore_broadcasts" = 1;
  boot.kernel.sysctl."net.ipv4.icmp_ignore_bogus_error_responses" = 1;

  # Kernel hardening (ptrace isolation, hide kernel pointers/dmesg, lock down BPF/kexec/TTY/io_uring/core dumps)
  boot.kernel.sysctl."kernel.yama.ptrace_scope" = 1;
  boot.kernel.sysctl."kernel.kptr_restrict" = 2;
  boot.kernel.sysctl."kernel.dmesg_restrict" = 1;
  boot.kernel.sysctl."kernel.unprivileged_bpf_disabled" = 1;
  boot.kernel.sysctl."net.core.bpf_jit_harden" = 2;
  boot.kernel.sysctl."kernel.kexec_load_disabled" = 1;
  boot.kernel.sysctl."kernel.perf_event_paranoid" = 2;
  boot.kernel.sysctl."vm.unprivileged_userfaultfd" = 0;
  boot.kernel.sysctl."kernel.io_uring_disabled" = 1;
  boot.kernel.sysctl."vm.memfd_noexec" = 1;
  boot.kernel.sysctl."vm.mmap_min_addr" = 65536;
  boot.kernel.sysctl."dev.tty.ldisc_autoload" = 0;
  boot.kernel.sysctl."dev.tty.legacy_tiocsti" = 0;
  boot.kernel.sysctl."fs.suid_dumpable" = 0;
  boot.kernel.sysctl."fs.protected_symlinks" = 1;
  boot.kernel.sysctl."fs.protected_hardlinks" = 1;
  boot.kernel.sysctl."fs.protected_fifos" = 2;
  boot.kernel.sysctl."fs.protected_regular" = 2;
  boot.kernel.sysctl."kernel.sysrq" = 4;
  # Override nixpkgs systemd-coredump's mkDefault cleanly without priority collision
  boot.kernel.sysctl."kernel.core_pattern" = lib.mkOverride 950 "|${pkgs.coreutils}/bin/false";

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

  # Declarative systemd sandboxing for high-exposure background daemons
  # (audited via `systemd-analyze security`)
  systemd.services = {
    usbguard-dbus.serviceConfig = {
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      PrivateNetwork = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectKernelLogs = true;
      NoNewPrivileges = true;
      LockPersonality = true;
      RestrictSUIDSGID = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      MemoryDenyWriteExecute = true;
      RestrictAddressFamilies = [ "AF_UNIX" ];
      CapabilityBoundingSet = "";
      SystemCallArchitectures = "native";
    };

    smartd.serviceConfig = {
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateNetwork = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectKernelLogs = true;
      NoNewPrivileges = true;
      LockPersonality = true;
      RestrictSUIDSGID = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      MemoryDenyWriteExecute = true;
      RestrictAddressFamilies = [ "AF_UNIX" ];
      SystemCallArchitectures = "native";
    };

    # Keep ProtectKernelTunables off because ExecStartPre runs `udevadm trigger`
    # (writes /sys/.../uevent), and keep /var/lib/lockdown writable for iPhone pairing.
    usbmuxd.serviceConfig = {
      ProtectSystem = "full";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateNetwork = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectKernelLogs = true;
      NoNewPrivileges = true;
      LockPersonality = true;
      RestrictSUIDSGID = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      MemoryDenyWriteExecute = true;
      RestrictAddressFamilies = [ "AF_UNIX" "AF_NETLINK" ];
      SystemCallArchitectures = "native";
    };

    cups.serviceConfig = {
      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectKernelLogs = true;
      LockPersonality = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
    };
  };

  # NixOS security invariants — fail evaluation/build if critical guardrails ever regress
  assertions = [
    {
      assertion = config.networking.firewall.enable;
      message = "security.nix: networking.firewall.enable must stay true";
    }
    {
      assertion = !config.boot.loader.systemd-boot.editor;
      message = "security.nix: boot.loader.systemd-boot.editor must stay false to prevent boot-time kernel-parameter tampering";
    }
    {
      assertion = lib.unique config.nix.settings.trusted-users == [ "root" ];
      message = "security.nix: nix.settings.trusted-users must stay strictly [ \"root\" ]";
    }
    {
      assertion = lib.unique config.nix.settings.allowed-users == [ "@wheel" ];
      message = "security.nix: nix.settings.allowed-users must stay [ \"@wheel\" ]";
    }
  ];
}
