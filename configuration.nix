# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, inputs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
      ./modules/system/desktop.nix
      ./modules/system/hardware.nix
      ./modules/system/security.nix
      ./modules/system/networking.nix
      ./modules/system/virtualisation.nix
      ./modules/system/power.nix
    ];

  nixpkgs.hostPlatform = "x86_64-linux";

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    download-buffer-size = 128 * 1024 * 1024;

    # Optimizations
    # Keep only root trusted; @wheel is effectively root-equivalent in Nix,
    # and `nh` / `sudo nixos-rebuild` already elevate to root.
    trusted-users = [ "root" ];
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
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 3;
  boot.tmp.cleanOnBoot = true;

  # Allow TRIM and bypass dm-crypt workqueues for lower latency on the DRAM-less NVMe SSD
  boot.initrd.luks.devices."luks-adcf7bf9-0b1d-4779-a963-9e4a1a922e28" = {
    allowDiscards = true;
    bypassWorkqueues = true;
  };

  # Prevent desktop freezes if a runaway build/browser/agent exhausts RAM
  services.earlyoom = {
    enable = true;
    enableNotifications = true;
  };

  # Power management optimizations
  powerManagement.enable = true;

  boot.kernelParams = [
    "quiet"                # Less verbose boot messages
    "splash"               # Show splash screen
    "intel_iommu=on"       # VT-d DMA protection (important for Thunderbolt)
    "iommu=force"          # Enforce IOMMU isolation rather than passthrough
    "i915.enable_psr=1"    # Panel self-refresh - saves screen power
    "i915.enable_fbc=1"    # Framebuffer compression
    "i915.enable_guc=3"    # GuC/HuC firmware (better power management)
  ];

  # Plymouth boot splash
  boot.plymouth.enable = true;

  # user account.
  users.users.rex = {
    isNormalUser = true;
    description = "rex";
    extraGroups = [ "networkmanager" "wheel" "lp" "lpadmin" "dialout" ];
    packages = with pkgs; [ ];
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
