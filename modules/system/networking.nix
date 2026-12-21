{ config, pkgs, ... }:

let
  # Some captive portals hand out a DHCP domain or SSID whose sign-in redirect is bypassed by
  # our global DoT DNS override (9.9.9.9/1.1.1.1). For those links only, drop the static DNS
  # override so the link falls back to its DHCP-provided resolver; global settings stay intact
  # everywhere else. DNSSEC validation uses `allow-downgrade` globally below.
  resolvectl = "${config.systemd.package}/bin/resolvectl";
  captivePortalDispatcher = pkgs.writeShellScript "nm-captive-portal" ''
    set -eu
    # connectivity-change / dns-change pass an empty $1; a non-empty iface check would exit 1 and spam NM logs.
    iface="''${1:-}"
    action="''${2:?}"

    captive_portal_network() {
      # Query resolved's current domain state for the link rather than this event's env vars:
      # a dhcp6-change event carries no IP4_DOMAINS/DHCP4_DOMAIN_NAME even while still on the
      # same captive-portal network, which previously caused it to flip the override back off.
      local domains
      domains="$(${resolvectl} domain "$iface" 2>/dev/null || true)"
      for domain in portal-a.example portal-b.example; do
        case "$domains" in *"$domain"*) return 0 ;; esac
      done
      # Some portals advertise no DHCP domain option at all, so fall back to matching
      # NetworkManager's CONNECTION_ID.
      case "''${CONNECTION_ID:-}" in *CaptivePortal*) return 0 ;; esac
      return 1
    }

    case "$action" in
      up|dhcp4-change|dhcp6-change)
        if [[ -z "$iface" ]]; then
          exit 0
        fi
        if captive_portal_network; then
          ${resolvectl} dns "$iface" "" || true
        fi
        ;;
    esac
  '';
in
{
  networking.hostName = "thinkpad";

  # Enable networking
  networking.networkmanager.enable = true;
  # Use iwd instead of wpa_supplicant: avoids wpa_supplicant 2.12 FT-802.1X roaming
  # failures (status=55 INVALID_FTIE / "FT: Failed to set PTK to the driver") on
  # enterprise Aruba eduroam clusters with Intel AX211.
  networking.networkmanager.wifi.backend = "iwd";

  # Faster boot - don't wait for network
  systemd.services.NetworkManager-wait-online.enable = false;

  # DNS settings for surfshark-vpn
  services.resolved = {
    enable = true;
    settings = {
      Resolve = {
        # allow-downgrade: validate when the server supports DNSSEC, skip silently when it
        # doesn't. Strict "yes" breaks on unsigned local-only domains (router admin pages,
        # captive portals).
        DNSSEC = "allow-downgrade";
        DNSOverTLS = "opportunistic";
        # Disable LLMNR (port 5355 spoofing vector on campus/public Wi-Fi) and
        # resolved's mDNS responder (Avahi handles .local discovery).
        LLMNR = "false";
        MulticastDNS = "false";
        DNS = [ "9.9.9.9#dns.quad9.net" "208.67.222.222#dns.opendns.com" "1.1.1.1#cloudflare-dns.com" ];
        FallbackDNS = [ "8.8.8.8#dns.google" ];
      };
    };
  };
  networking.resolvconf.enable = false;
  networking.networkmanager.dns = "systemd-resolved";

  networking.networkmanager.dispatcherScripts = [
    { source = captivePortalDispatcher; type = "basic"; }
  ];

  # WiFi MAC randomization for privacy
  networking.networkmanager.wifi.macAddress = "random";
  networking.networkmanager.wifi.scanRandMacAddress = true;

  # IPv6 privacy extensions (temporary addresses; NixOS sets default.use_tempaddr = 2)
  networking.networkmanager.connectionConfig."ipv6.ip6-privacy" = 2;
  boot.kernel.sysctl."net.ipv6.conf.all.use_tempaddr" = 2;

  # NetworkManager's "shared" mode (Wi-Fi hotspot) sets per-interface forwarding
  # but not the global switch, so without this the hotspot hands out DHCP leases
  # and DNS but never actually routes clients to the internet.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Time zone
  time.timeZone = "Europe/London";

  # Locale settings
  i18n.defaultLocale = "es_AR.UTF-8";

  i18n.extraLocaleSettings = {
    LC_MONETARY = "en_GB.UTF-8";    
    LC_TIME = "en_GB.UTF-8";
    LC_NUMERIC = "en_GB.UTF-8";
    LC_PAPER = "en_GB.UTF-8";
  };
}