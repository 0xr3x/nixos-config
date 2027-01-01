# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ pkgs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
      ./modules/system/desktop.nix
      ./modules/system/hardware.nix
      ./modules/system/security.nix
      ./modules/system/secrets.nix
      ./modules/system/networking.nix
      ./modules/system/virtualisation.nix
      ./modules/system/power.nix
      ./modules/system/backup.nix
    ];

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    download-buffer-size = 128 * 1024 * 1024;

    # Optimizations
    # Keep only root trusted; @wheel is effectively root-equivalent in Nix,
    # and `nh` / `sudo nixos-rebuild` already elevate to root.
    # Restrict nix-daemon socket access to @wheel so unprivileged service accounts cannot interact with it.
    trusted-users = [ "root" ];
    allowed-users = [ "@wheel" ];
    max-jobs = "auto";
    cores = 0;

    # Binary cache substituters
    substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];

    # Better error messages and debugging
    log-lines = 25;
    show-trace = true;
    fallback = true;
  };

  # Scheduled store deduplication (avoids synchronous hard-linking overhead on the DRAM-less NVMe)
  nix.optimise = {
    automatic = true;
    dates = [ "weekly" ];
  };

  # Nix helper + safe weekly GC (always retains at least 5 generations even after >30 days idle)
  programs.nh = {
    enable = true;
    flake = "/home/rex/nixos-config";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 30d --keep 5";
    };
  };

  # Bootloader.
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 10;
    # Block boot-time kernel-parameter tampering (e.g. stripping iommu=force or injecting rd.break)
    editor = false;
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 3;
  # Keep /tmp in RAM (46 GiB available; avoids encrypted writes to the DRAM-less NVMe)
  boot.tmp.useTmpfs = true;

  # Allow TRIM and bypass dm-crypt workqueues for lower latency on the DRAM-less NVMe SSD
  boot.initrd.luks.devices."luks-adcf7bf9-0b1d-4779-a963-9e4a1a922e28" = {
    # Deliberate trade-off: leaks free-space metadata on offline disk inspection, accepted to
    # prevent accelerated wear and write-cliff degradation on this DRAM-less NVMe.
    allowDiscards = true;
    bypassWorkqueues = true;
  };
  services.fstrim.enable = true;

  # Cap systemd journal size (default allows up to 4 GiB)
  services.journald.settings.Journal = {
    SystemMaxUse = "500M";
    MaxRetentionSec = "1month";
  };

  # Prevent desktop freezes if a runaway build/browser/agent exhausts RAM.
  # Thresholds account for the 48 GiB hibernation swapfile (~68% of total swap) so earlyoom
  # triggers as soon as zram fills rather than thrashing 40+ GiB onto NVMe.
  services.earlyoom = {
    enable = true;
    enableNotifications = true;
    freeMemThreshold = 10;
    freeSwapThreshold = 70;
    freeSwapKillThreshold = 65;
  };

  # Time zone & locale
  time.timeZone = "Europe/London";

  i18n.defaultLocale = "es_AR.UTF-8";
  i18n.extraLocaleSettings = {
    LC_MONETARY = "en_GB.UTF-8";
    LC_TIME = "en_GB.UTF-8";
    LC_NUMERIC = "en_GB.UTF-8";
    LC_PAPER = "en_GB.UTF-8";
  };

  # Note: security.protectKernelImage = true is intentionally NOT enabled because
  # it disables hibernation and breaks `suspend-then-hibernate` in modules/system/power.nix.
  boot.kernelParams = [
    "quiet"                     # Less verbose boot messages
    "splash"                    # Show splash screen
    "intel_iommu=on"            # VT-d DMA protection (important for Thunderbolt)
    "iommu=force"               # Enforce IOMMU isolation rather than passthrough
    "iommu.strict=1"            # Synchronously invalidate IOTLB on unmap (prevents stale-DMA window)
    "efi=disable_early_pci_dma" # Disable PCI bus-mastering DMA before IOMMU initialization
    "slab_nomerge"              # Prevent slab cache merging (mitigates cross-cache heap exploits)
    "init_on_alloc=1"           # Zero newly allocated slab/page memory (mitigates UAF/info leaks)
    "page_alloc.shuffle=1"      # Randomize page allocator freelists
    "randomize_kstack_offset=on" # Randomize kernel stack offset on every syscall
    "vsyscall=none"             # Disable legacy fixed-address vsyscall page (ROP target)
    "systemd.ssh_auto=no"       # Disable systemd's automatic SSH-over-AF_VSOCK/socket generator
    "i915.enable_guc=3"         # GuC/HuC firmware (PSR2 and FBC are auto-enabled by default on Gen 12+)
  ];

  # Plymouth boot splash
  boot.plymouth.enable = true;

  # user account.
  users.users.rex = {
    isNormalUser = true;
    description = "rex";
    # Least privilege: serial devices use udev TAG+="uaccess" (hardware.nix) instead of `dialout`,
    # and CUPS printer administration uses `sudo` instead of `lpadmin`.
    extraGroups = [ "networkmanager" "wheel" "lp" ];
  };

  environment.systemPackages = with pkgs; [
    git
    wget
    curl
    unzip
    pciutils  # lspci
    usbutils  # lsusb
  ];

  # Shell configuration
  programs.bash.completion.enable = true;

  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?

}
