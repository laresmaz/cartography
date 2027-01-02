# NetworkManager with random MACs, nftables, encrypted DNS through Quad9, and .local names resolved but not announced.
{config, ...}: {
  flake.modules.nixos.nixos = {pkgs, ...}: let
    # Wi-Fi names listed in cartography-private get the network's own DNS while connected, so login pages work.
    dnsExceptions = pkgs.writeShellApplication {
      name = "dns-exceptions";
      runtimeInputs = [pkgs.networkmanager pkgs.gnugrep pkgs.systemd pkgs.coreutils];
      text = ''
        override="/run/systemd/resolved.conf.d/dns-exception-''${CONNECTION_UUID:-none}.conf"
        case "$2" in
        up)
          ssid=$(nmcli -g 802-11-wireless.ssid connection show uuid "''${CONNECTION_UUID:-}" 2>/dev/null) || exit 0
          [ -n "$ssid" ] && grep -qxF -- "$ssid" ${config.flake.lib.private "/network/dns-exceptions.txt" (pkgs.writeText "dns-exceptions.txt" "")} || exit 0
          mkdir -p /run/systemd/resolved.conf.d
          printf '[Resolve]\nDNS=\nDomains=\nDNSOverTLS=opportunistic\n' >"$override"
          systemctl restart systemd-resolved
          ;;
        down)
          [ -e "$override" ] || exit 0
          rm "$override"
          systemctl restart systemd-resolved
          ;;
        esac
      '';
    };
  in {
    systemd.services.systemd-networkd-wait-online.enable = false;

    networking = {
      networkmanager = {
        enable = true;
        wifi.macAddress = "random";
        ethernet.macAddress = "random";
        # Nothing the network sees stays fixed: no hostname in DHCP, DHCP IDs follow the random MAC, temporary IPv6.
        settings.connection = {
          "ipv4.dhcp-send-hostname" = false;
          "ipv6.dhcp-send-hostname" = false;
          "ipv4.dhcp-client-id" = "mac";
          "ipv6.dhcp-duid" = "ll";
          "ipv6.ip6-privacy" = 2;
        };
        dispatcherScripts = [
          {
            type = "basic";
            source = pkgs.lib.getExe dnsExceptions;
          }
        ];
      };
      nftables.enable = true;
    };

    services = {
      # Every lookup goes over TLS to Quad9, then Mullvad (both no-logging), never to the network's own DNS; "~." routes all names here.
      # Quad9 comes first because the home Wi-Fi cannot reach Mullvad's DNS at all.
      resolved = {
        enable = true;
        settings.Resolve = {
          DNS = ["9.9.9.9#dns.quad9.net" "2620:fe::fe#dns.quad9.net" "194.242.2.2#dns.mullvad.net" "2a07:e340::2#dns.mullvad.net"];
          Domains = ["~."];
          DNSOverTLS = true;
          FallbackDNS = [];
          # Avahi already resolves .local names; these two would answer to the hostname on every network.
          LLMNR = false;
          MulticastDNS = false;
        };
      };

      # Finds .local names on the network without announcing this machine's.
      avahi = {
        enable = true;
        nssmdns4 = true;
      };
    };
  };
}
