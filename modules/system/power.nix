{ pkgs, ... }:

{
  powerManagement.enable = true;

  # Power & battery inspection CLI tools
  environment.systemPackages = with pkgs; [
    acpi
    brightnessctl
    powertop
  ];

  # TLP tuned for Intel 12th Gen Alder Lake (i5-1240P) HWP race-to-idle
  services.tlp = {
    enable = true;
    settings = {
      # Active HWP powersave governor lets the CPU hit full turbo on load while staying cool/quiet at idle
      CPU_SCALING_GOVERNOR_ON_AC = "powersave";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";

      # Allow full burst performance on battery so short tasks finish faster and return to deep C-states
      CPU_MIN_PERF_ON_AC = 0;
      CPU_MAX_PERF_ON_AC = 100;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_MAX_PERF_ON_BAT = 100;

      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 1;

      PLATFORM_PROFILE_ON_AC = "balanced";
      PLATFORM_PROFILE_ON_BAT = "low-power";

      # Runtime PM on both AC and battery
      RUNTIME_PM_ON_AC = "auto";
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

  # Tune VM for zram (no multi-page spinning-disk readahead) and 46 GiB RAM
  boot.kernel.sysctl."vm.page-cluster" = 0;
  boot.kernel.sysctl."vm.vfs_cache_pressure" = 50;

  # Swap file for hibernation, sized to hold RAM (46 GiB). It lives on the LUKS root, so the image is encrypted at rest.
  # systemd initrd finds the resume location itself via the HibernateLocation EFI variable.
  swapDevices = [ { device = "/var/lib/swapfile"; size = 48 * 1024; } ];

  # Suspend first, then write RAM to disk and power off, so a closed laptop doesn't drain the battery flat
  systemd.sleep.settings.Sleep.HibernateDelaySec = "30min";

  # Laptop lid and power button actions (leave idle sleep to KDE PowerDevil so AC/battery profiles & media work)
  services.logind.settings = {
    Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "lock";
      HandlePowerKey = "suspend-then-hibernate";
    };
  };
}
