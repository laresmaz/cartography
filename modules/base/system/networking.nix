# NetworkManager with random MACs, nftables, DNS over TLS where offered, and .local names resolved but not announced.
{
  flake.modules.nixos.nixos = {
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
      };
      nftables.enable = true;
    };

    services = {
      # DNS resolver
      resolved = {
        enable = true;
        settings.Resolve.DNSOverTLS = "opportunistic";
      };

      # Finds .local names on the network without announcing this machine's.
      avahi = {
        enable = true;
        nssmdns4 = true;
      };
    };
  };
}
