{ config, pkgs, ... }:

{
  # TLP for power management
  services.tlp = {
    enable = true;
    settings = {
      # CPU settings - AGGRESSIVE power saving on battery
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";

      # Limit CPU to 50% max performance on battery
      CPU_MIN_PERF_ON_AC = 0;
      CPU_MAX_PERF_ON_AC = 100;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_MAX_PERF_ON_BAT = 50;

      # Disable turbo boost on battery
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 0;

      # Platform profile
      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "low-power";

      # Disk settings
      DISK_DEVICES = "nvme0n1";
      DISK_IOSCHED = "none";

      # Aggressive runtime PM on battery
      RUNTIME_PM_ON_AC = "on";
      RUNTIME_PM_ON_BAT = "auto";

      # USB autosuspend
      USB_AUTOSUSPEND = 1;

      # WiFi power saving
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = "on";
    };
  };

  # Intel DPTF thermal daemon (cooler thermals, quieter fan, better battery/boost on Alder Lake)
  services.thermald.enable = true;

  # Disable conflicting services
  services.power-profiles-daemon.enable = false;
  # Don't enable powerManagement.powertop (powertop --auto-tune conflicts with TLP's USB/PCI tuning;
  # the `powertop` CLI stays installed in home.nix for manual inspection).

  # Compressed in-RAM swap (higher priority than the hibernation swap file below)
  zramSwap.enable = true;

  # Swap file for hibernation, sized to hold RAM (46 GiB). It lives on the LUKS root, so the image is encrypted at rest.
  # The systemd initrd finds the resume location itself (HibernateLocation EFI variable), so no resume_offset is needed.
  swapDevices = [ { device = "/var/lib/swapfile"; size = 48 * 1024; } ];

  # Suspend first, then write RAM to disk and power off, so a closed laptop doesn't drain the battery flat
  systemd.sleep.settings.Sleep.HibernateDelaySec = "30min";

  # Laptop lid actions
  services.logind.settings = {
    Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "lock";
      HandlePowerKey = "suspend-then-hibernate";
      IdleAction = "suspend-then-hibernate";
      IdleActionSec = "5min";
    };
  };
}
