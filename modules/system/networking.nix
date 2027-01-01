{ config, pkgs, ... }:

let
  resolvectl = "${config.systemd.package}/bin/resolvectl";
  nmcli = "${pkgs.networkmanager}/bin/nmcli";
  sysctl = "${pkgs.procps}/bin/sysctl";

  # Explicit opt-in helper for captive-portal Wi-Fi networks so plaintext DNS
  # fallback is never triggered automatically by attacker-controlled DHCP fields
  # or SSID names.
  captivePortalDns = pkgs.writeShellApplication {
    name = "captive-portal-dns";
    text = ''
      usage() {
        printf '%s\n' \
          "Usage:" \
          "  captive-portal-dns on <iface>     Temporarily allow plaintext DHCP DNS on <iface> for captive-portal login" \
          "  captive-portal-dns off <iface>    Restore strict DoT/DNSSEC on <iface> and flush DNS cache" \
          "  captive-portal-dns status [iface] Show systemd-resolved status" >&2
        exit 1
      }

      cmd="''${1:-}"
      iface="''${2:-}"

      case "$cmd" in
        on)
          [[ $# -eq 2 && -n "$iface" ]] || usage
          "${resolvectl}" dnsovertls "$iface" no
          "${resolvectl}" dnssec "$iface" no
          "${resolvectl}" domain "$iface" "~."
          "${resolvectl}" flush-caches
          echo "Captive-portal mode ENABLED on $iface (plaintext DHCP DNS allowed)."
          echo "Run 'captive-portal-dns off $iface' as soon as portal sign-in completes."
          ;;
        off)
          [[ $# -eq 2 && -n "$iface" ]] || usage
          "${resolvectl}" dnsovertls "$iface" ""
          "${resolvectl}" dnssec "$iface" ""
          "${resolvectl}" domain "$iface" ""
          "${resolvectl}" reset-server-features
          "${resolvectl}" flush-caches
          echo "Captive-portal mode DISABLED on $iface (strict DoT/DNSSEC restored; cache flushed)."
          ;;
        status)
          [[ $# -le 2 ]] || usage
          if [[ -n "$iface" ]]; then
            exec "${resolvectl}" status "$iface"
          else
            exec "${resolvectl}" status
          fi
          ;;
        *)
          usage
          ;;
      esac
    '';
  };

  # NetworkManager's "shared" mode (Wi-Fi hotspot) sets per-interface forwarding
  # but not the global switch. Toggle net.ipv4.ip_forward dynamically so IPv4
  # forwarding is enabled only while a shared connection is active.
  hotspotForwardDispatcher = pkgs.writeShellScript "nm-hotspot-ip-forward" ''
    set -euo pipefail

    action="''${2:-}"
    case "$action" in
      up|down|reapply) ;;
      *) exit 0 ;;
    esac

    has_shared_connection() {
      local uuid method
      while IFS= read -r uuid; do
        [[ -z "$uuid" ]] && continue
        method="$("${nmcli}" -g ipv4.method connection show uuid "$uuid" 2>/dev/null || true)"
        if [[ "$method" == "shared" ]]; then
          return 0
        fi
      done < <("${nmcli}" -t -f UUID connection show --active 2>/dev/null || true)
      return 1
    }

    if has_shared_connection; then
      "${sysctl}" -q -w net.ipv4.ip_forward=1
    else
      "${sysctl}" -q -w net.ipv4.ip_forward=0
    fi
  '';
in
{
  networking.hostName = "workstation";

  # Enable networking
  networking.networkmanager.enable = true;
  # Use iwd instead of wpa_supplicant: avoids wpa_supplicant 2.12 FT-802.1X roaming
  # failures (status=55 INVALID_FTIE / "FT: Failed to set PTK to the driver") on
  # enterprise Aruba eduroam clusters with Intel AX211.
  networking.networkmanager.wifi.backend = "iwd";

  # Faster boot - don't wait for network
  systemd.services.NetworkManager-wait-online.enable = false;

  # No cellular WWAN card on this workstation; disable ModemManager to reduce daemon attack surface
  networking.modemmanager.enable = false;

  # DNS settings for surfshark-vpn
  services.resolved = {
    enable = true;
    settings = {
      Resolve = {
        # allow-downgrade: validate when the server supports DNSSEC, skip silently when it
        # doesn't. Strict "yes" breaks on unsigned local-only domains (router admin pages,
        # captive portals).
        DNSSEC = "allow-downgrade";
        # Strict authenticated DNS-over-TLS: verify TLS certificates against the SNI hostnames
        # below and refuse plaintext downgrade. Use `captive-portal-dns` to opt in manually on
        # captive-portal Wi-Fi networks.
        DNSOverTLS = "yes";
        # Disable LLMNR (UDP 5355) and mDNS (UDP 5353) to prevent local name-resolution
        # spoofing on untrusted/public Wi-Fi.
        LLMNR = "false";
        MulticastDNS = "false";
        DNS = [ "9.9.9.9#dns.quad9.net" "208.67.222.222#dns.opendns.com" "1.1.1.1#cloudflare-dns.com" ];
        FallbackDNS = [ "8.8.8.8#dns.google" ];
        # Route all default DNS queries exclusively to the global DoT servers above
        # rather than querying untrusted per-link DHCP resolvers in parallel.
        Domains = [ "~." ];
      };
    };
  };
  networking.resolvconf.enable = false;
  networking.networkmanager.dns = "systemd-resolved";

  # Bootstrap time over IP-based anycast NTP (Cloudflare + Google) without relying
  # on DNS. Prevents a boot deadlock if the CMOS RTC resets while strict DoT + DNSSEC
  # cannot validate certificates or RRSIGs until the clock is synced.
  services.timesyncd.servers = [
    "162.159.200.1"
    "162.159.200.123"
    "216.239.35.0"
    "216.239.35.4"
  ];

  environment.systemPackages = [ captivePortalDns ];

  networking.networkmanager.dispatcherScripts = [
    { source = hotspotForwardDispatcher; type = "basic"; }
  ];

  # WiFi MAC randomization for privacy
  networking.networkmanager.wifi.macAddress = "random";
  networking.networkmanager.wifi.scanRandMacAddress = true;

  # IPv6 privacy extensions (temporary addresses; NixOS sets default.use_tempaddr = 2)
  networking.networkmanager.connectionConfig."ipv6.ip6-privacy" = 2;
  boot.kernel.sysctl."net.ipv6.conf.all.use_tempaddr" = 2;

  # Keep IPv4 forwarding disabled by default; hotspotForwardDispatcher enables it
  # dynamically only while a NetworkManager "shared" (hotspot) connection is active.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 0;
}