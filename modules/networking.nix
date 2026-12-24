{ pkgs, ... }: {
  # Enable NetworkManager by default
  networking.networkmanager.enable = true;

  networking.firewall = {
    enable = true;
    allowedTCPPortRanges = [
      {
        from = 1714;
        to = 1764;
      } # KDE Connect
      {
        from = 20000;
        to = 20999;
      } # Experiments
      # t3 code
      {
        from = 13773;
        to = 13773;
      }
    ];
    allowedUDPPortRanges = [
      {
        from = 1714;
        to = 1764;
      } # KDE Connect
      {
        from = 20000;
        to = 20999;
      } # Experiments
      # t3 code
      {
        from = 13773;
        to = 13773;
      }
    ];
  };

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings = {
      # X11Forwarding = true;
      PermitRootLogin = "no"; # disable root login
      PasswordAuthentication = false; # disable password login
    };
    openFirewall = true;
  };

  # VPN
  services.mullvad-vpn.enable = true;

  # Let Tailscale coexist with Mullvad: mark tailnet traffic with Mullvad's
  # split-tunnel marks so its firewall and routing leave it alone. This lives
  # in its own table, so Mullvad recreating its tables does not remove it.
  systemd.services.mullvad-tailscale =
    let
      mark = "ct mark set 0x00000f41 meta mark set 0x6d6f6c65";
      # Tailnet CGNAT range plus the office subnet routes from the OpenWrt One.
      v4 = "{ 100.64.0.0/10, 10.0.5.1/32, 10.93.130.0/24 }";
      rules = pkgs.writeText "mullvad-tailscale.nft" ''
        table inet mullvad-tailscale
        delete table inet mullvad-tailscale
        table inet mullvad-tailscale {
          chain outgoing {
            type route hook output priority -100; policy accept;
            ip daddr ${v4} ${mark}
            ip6 daddr fd7a:115c:a1e0::/48 ${mark}
          }
          chain incoming {
            type filter hook input priority -100; policy accept;
            iifname "tailscale0" ${mark}
          }
        }
      '';
    in
    {
      description = "Exclude Tailscale traffic from Mullvad";
      wantedBy = [ "multi-user.target" ];
      after = [
        "nftables.service"
        "firewall.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.nftables}/bin/nft -f ${rules}";
        ExecStop = "${pkgs.nftables}/bin/nft delete table inet mullvad-tailscale";
      };
    };

  # systemd-resolved
  services.resolved.enable = true;

  # transmission torrents
  services.transmission = {
    package = pkgs.transmission_4;
    enable = true;
    openFirewall = true;
  };
}
