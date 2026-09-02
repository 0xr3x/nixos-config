{ config, pkgs, ... }:

let
  # Some captive portals (BT Wi‑Fi's portal-a.example, captive portals) hand out a
  # DHCP domain but our global DNS override (1.1.1.1/8.8.8.8) bypasses the portal's own resolver,
  # so it never gets a chance to hijack queries and redirect to the sign-in page. For that link
  # only: drop the static DNS override so it falls back to the DHCP-provided (portal) resolver;
  # global settings stay as-is everywhere else. DNSSEC validation is handled globally via
  # `DNSSEC = "allow-downgrade"` below, so this script no longer needs to touch it per-link.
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
      # CaptivePortal's DHCP server advertises no domain option at all (captive portal SSIDs),
      # so there's nothing for the check above to match on that network. Fall back to matching
      # the connection/SSID name, which NetworkManager passes to dispatcher scripts as CONNECTION_ID.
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

  # Faster boot - don't wait for network
  systemd.services.NetworkManager-wait-online.enable = false;

  # DNS settings for surfshark-vpn
  services.resolved = {
    enable = true;
    settings = {
      Resolve = {
        # allow-downgrade: validate when the server supports DNSSEC, skip silently when it
        # doesn't. Strict "yes" kept breaking on unsigned local-only domains (router admin
        # pages, captive portals) on every new network - CaptivePortal, BT Wi-Fi, local routers
        # router.local - and would keep doing so on every future one.
        DNSSEC = "allow-downgrade";
        DNSOverTLS = "opportunistic";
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

  # IPv6 privacy extensions (temporary addresses)
  networking.networkmanager.connectionConfig."ipv6.ip6-privacy" = 2;
  boot.kernel.sysctl."net.ipv6.conf.all.use_tempaddr" = 2;

  # NetworkManager's "shared" mode (Wi-Fi hotspot) sets per-interface forwarding
  # but not the global switch, so without this the hotspot hands out DHCP leases
  # and DNS but never actually routes clients to the internet.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Time zone
  time.timeZone = "America/Argentina/Buenos_Aires";

  # Locale settings
  i18n.defaultLocale = "es_AR.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "es_AR.UTF-8";
    LC_IDENTIFICATION = "es_AR.UTF-8";
    LC_MEASUREMENT = "es_AR.UTF-8";
    LC_MONETARY = "es_AR.UTF-8";
    LC_NAME = "es_AR.UTF-8";
    LC_NUMERIC = "es_AR.UTF-8";
    LC_PAPER = "es_AR.UTF-8";
    LC_TELEPHONE = "es_AR.UTF-8";
    LC_TIME = "es_AR.UTF-8";
  };
}
