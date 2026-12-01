# NetworkManager, nftables, DNS over TLS where offered, and mDNS for .local names.
{
  flake.modules.nixos.nixos = {
    systemd.services.systemd-networkd-wait-online.enable = false;

    networking = {
      networkmanager.enable = true;
      nftables.enable = true;
    };

    services = {
      # DNS resolver
      resolved = {
        enable = true;
        settings.Resolve.DNSOverTLS = "opportunistic";
      };

      # network discovery, mDNS
      avahi = {
        enable = true;
        nssmdns4 = true;
        publish = {
          enable = true;
          domain = true;
          userServices = true;
        };
      };
    };
  };
}
