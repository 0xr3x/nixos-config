{ config, pkgs, ... }:

{
  # Enable CUPS to print documents (client only — don't expose CUPS server on the firewall)
  services.printing = {
    enable = true;
    browsed.enable = false;
    openFirewall = false;
  };

  # Disable Avahi mDNS (UDP 5353 + nssmdns4) to prevent .local name spoofing and LAN
  # service exposure on public Wi-Fi (consistent with resolved's MulticastDNS = "false").
  services.avahi.enable = false;

  # Enable sound with PipeWire + higher-quality BlueZ codecs
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber = {
      enable = true;
      extraConfig."10-bluez" = {
        "monitor.bluez.properties" = {
          "bluez5.enable-sbc-xq" = true;
          "bluez5.enable-msbc" = true;
          "bluez5.enable-hw-volume" = true;
        };
      };
    };
  };

  # Fingerprint reader
  services.fprintd.enable = true;
  security.pam.services = {
    login.fprintAuth = true;
    kscreenlocker.fprintAuth = true;
    polkit-1.fprintAuth = true;
    sudo = {
      # Short single-try timeout so sudo falls through promptly to password when docked/lid closed
      rules.auth.fprintd = {
        order = config.security.pam.services.sudo.rules.auth.unix.order - 10;
        control = "sufficient";
        modulePath = "${pkgs.fprintd}/lib/security/pam_fprintd.so";
        args = [ "max-tries=1" "timeout=5" ];
      };
    };
  };

  # Hardware video acceleration (Intel Gen 12 Alder Lake Iris Xe)
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      vpl-gpu-rt
    ];
  };

  # Bluetooth (off at boot in public spaces; enable Experimental for battery reporting in Plasma)
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
    settings.General = {
      Experimental = true;
      FastConnectable = true;
    };
  };

  # YubiKey: udev rules (hardware.yubikey was removed upstream)
  services.udev.packages = [ pkgs.yubikey-personalization ];
  # USB-serial dongles + ESP32-C3 CDC (Xteink X4) at 303a:1001 — Web Serial / esptool; see
  # https://github.com/crosspoint-reader/xteink-flasher/issues/4
  # SUBSYSTEMS=="usb" so ATTRS match the USB ancestor; ModemManager can grab ttyACM and break Web Serial
  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEMS=="usb-serial", TAG+="uaccess"

    SUBSYSTEM=="tty", KERNEL=="ttyACM[0-9]*", SUBSYSTEMS=="usb", ATTRS{idVendor}=="303a", ATTRS{idProduct}=="1001", MODE="0660", GROUP="dialout", TAG+="uaccess", ENV{ID_MM_DEVICE_IGNORE}="1"
  '';
  # CCID smart card interface for PIV / ykman
  services.pcscd.enable = true;

  # Load rtc_cmos in stage 1 (initrd) so Linux's rtc_hctosys runs before stage-2
  # systemd-timesyncd restores /var/lib/systemd/timesync/clock. Without this, a
  # dead/reset CMOS battery causes late udev loading of rtc_cmos to overwrite the
  # clock backwards to 2001-01-01, breaking TLS certificate validation for DoT.
  boot.initrd.kernelModules = [ "rtc_cmos" ];

  # Firmware updates and NVMe health monitoring
  services.fwupd.enable = true;
  services.smartd = {
    enable = true;
    notifications.systembus-notify.enable = true;
  };
}
