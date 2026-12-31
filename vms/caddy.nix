{
  inputs,
  hosts,
  netbootSystem,
  pkgs,
  ...
}:
{
  imports = [ inputs.sops-nix.nixosModules.sops ];

  sops.secrets.caddy_gandi_token = {
    sopsFile = ../secrets/caddy-credentials.yaml;
    key = "gandi_token";
    restartUnits = [ "caddy-credentials.service" ];
  };
  systemd.tmpfiles.rules = [ "d /run/caddy-credentials 0711 root root - -" ];
  systemd.services.caddy-credentials = {
    requires = [ "sops-install-secrets.service" ];
    after = [
      "sops-install-secrets.service"
      "systemd-tmpfiles-setup.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ${pkgs.coreutils}/bin/install -m 0400 -o root -g root \
        /run/secrets/caddy_gandi_token /run/caddy-credentials/gandi-token
    '';
  };
  systemd.services."microvm-virtiofsd@caddy" = {
    requires = [ "caddy-credentials.service" ];
    after = [ "caddy-credentials.service" ];
  };

  microvm.vms.caddy.config =
    { lib, pkgs, ... }:
    let
      netbootBuild = netbootSystem.config.system.build;
      netbootIpxe = pkgs.writeText "netboot.ipxe" ''
        #!ipxe
        kernel bzImage init=${netbootBuild.toplevel}/init initrd=initrd ${lib.concatStringsSep " " netbootSystem.config.boot.kernelParams}
        initrd initrd
        boot
      '';
      netbootDir = pkgs.linkFarm "nixos-netboot-http" [
        {
          name = "bzImage";
          path = "${netbootBuild.kernel}/bzImage";
        }
        {
          name = "initrd";
          path = "${netbootBuild.netbootRamdisk}/initrd";
        }
        {
          name = "netboot.ipxe";
          path = netbootIpxe;
        }
        {
          name = "ipxe.efi";
          path = "${pkgs.ipxe}/ipxe.efi";
        }
      ];
    in
    {
      _module.args.hosts = hosts;
      imports = [ ../users/arthur/nixos.nix ];

      microvm = {
        hypervisor = "qemu";
        mem = 512;
        vcpu = 1;
        interfaces = [
          {
            type = "tap";
            id = "vm-caddy";
            mac = "02:00:00:00:00:15";
            tap.vhost = true;
          }
        ];
        shares = [
          {
            proto = "virtiofs";
            tag = "ro-store";
            source = "/nix/store";
            mountPoint = "/nix/.ro-store";
            readOnly = true;
          }
          {
            proto = "virtiofs";
            tag = "caddy-credentials";
            source = "/run/caddy-credentials";
            mountPoint = "/run/caddy-credentials";
            readOnly = true;
          }
        ];
        volumes = [
          {
            image = "/var/lib/microvms/caddy/var.img";
            mountPoint = "/var";
            size = 2048;
          }
        ];
      };

      networking = {
        hostName = "caddy";
        useDHCP = false;
        useNetworkd = true;
        firewall = {
          enable = true;
          interfaces.enp0s5.allowedUDPPorts = [
            67
            69
            4011
            5353
          ];
        };
      };
      systemd.network = {
        enable = true;
        networks."20-lan" = {
          matchConfig.Type = "ether";
          networkConfig = {
            Address = "192.168.0.11/24";
            Gateway = "192.168.0.1";
            DNS = [
              "192.168.0.1"
              "1.1.1.1"
            ];
            DHCP = "no";
            MulticastDNS = "resolve";
          };
        };
      };
      time.timeZone = "Europe/Brussels";
      users.users.arthur = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
      };
      security.sudo.wheelNeedsPassword = false;
      services.openssh = {
        enable = true;
        openFirewall = true;
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
        settings = {
          PasswordAuthentication = false;
          PermitRootLogin = "no";
        };
      };
      services.resolved = {
        enable = true;
        settings.Resolve.MulticastDNS = "resolve";
      };

      security.acme = {
        acceptTerms = true;
        defaults.email = "arthur@aheymans.xyz";
        certs."home.aheymans.xyz" = {
          extraDomainNames = [
            "hermes.aheymans.xyz"
            "m900.home.aheymans.xyz"
            "mj11.home.aheymans.xyz"
          ];
          dnsProvider = "gandiv5";
          dnsResolver = "1.1.1.1:53";
          credentialFiles.GANDIV5_PERSONAL_ACCESS_TOKEN_FILE = "/run/caddy-credentials/gandi-token";
        };
      };
      services.dnsmasq = {
        enable = true;
        resolveLocalQueries = false;
        settings = {
          port = 0; # Disable DNS; ProxyDHCP + TFTP only.
          interface = "enp0s5";
          bind-interfaces = true;
          dhcp-range = "192.168.0.0,proxy";
          enable-tftp = true;
          tftp-root = "${pkgs.ipxe}";

          dhcp-userclass = [
            "set:ipxe,iPXE"
            "set:uroot,u-root"
          ];
          dhcp-match = [
            "set:efi-x86_64,option:client-arch,7"
            "set:efi-x86_64,option:client-arch,9"
          ];
          dhcp-boot = [
            "tag:uroot,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:ipxe,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:!ipxe,tag:!uroot,tag:efi-x86_64,ipxe.efi"
            "tag:!ipxe,tag:!uroot,tag:!efi-x86_64,undionly.kpxe"
          ];
          pxe-service = [
            "tag:uroot,x86-64_EFI,NixOS Netboot,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:uroot,x86PC,NixOS Netboot,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:ipxe,x86-64_EFI,NixOS Netboot,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:ipxe,x86PC,NixOS Netboot,http://192.168.0.11/netboot/netboot.ipxe"
            "tag:!ipxe,tag:!uroot,x86-64_EFI,NixOS Netboot (UEFI),ipxe.efi"
            "tag:!ipxe,tag:!uroot,BC_EFI,NixOS Netboot (UEFI),ipxe.efi"
            "tag:!ipxe,tag:!uroot,x86PC,NixOS Netboot (BIOS),undionly.kpxe"
          ];
        };
      };

      services.caddy = {
        enable = true;
        openFirewall = true;
        virtualHosts = {
          "http://192.168.0.11" = {
            extraConfig = ''
              @external not remote_ip private_ranges 100.64.0.0/10
              respond @external "Forbidden" 403
              handle_path /netboot/* {
                root * ${netbootDir}
                file_server browse
              }
              respond 404
            '';
          };
          "home.aheymans.xyz" = {
            useACMEHost = "home.aheymans.xyz";
            extraConfig = ''
              @zigbee path /zigbee2mqtt /zigbee2mqtt/*
              handle @zigbee {
                # The unauthenticated Zigbee admin UI is not public.
                @external not remote_ip private_ranges 100.64.0.0/10
                respond @external "Zigbee2MQTT is only available on the LAN or VPN." 403
                redir /zigbee2mqtt /zigbee2mqtt/ 308
                reverse_proxy 192.168.0.10:8080
              }
              handle {
                reverse_proxy 192.168.0.10:8123
              }
            '';
          };
          # Hermes's Webapp enforces Nous Portal OAuth itself. A proxy login
          # wall would break the mobile and desktop apps' native sign-in.
          "hermes.aheymans.xyz" = {
            useACMEHost = "home.aheymans.xyz";
            extraConfig = ''
              @voice_inbox path /voice-inbox /voice-inbox/*
              handle @voice_inbox {
                reverse_proxy 192.168.0.8:9121
              }
              handle {
                reverse_proxy 192.168.0.8:9120 {
                  flush_interval -1
                  stream_close_delay 5m
                }
              }
            '';
          };
        }
        // lib.genAttrs [ "m900.home.aheymans.xyz" "mj11.home.aheymans.xyz" ] (domain: {
          useACMEHost = "home.aheymans.xyz";
          extraConfig = ''
            reverse_proxy {
              # Use resolved's mDNS-capable stub, not Go/NSS .local resolution.
              dynamic a ${lib.head (lib.splitString "." domain)}.local 13773 {
                resolvers 127.0.0.53
                versions ipv4
              }
              stream_close_delay 5m
            }
          '';
        });
      };

      systemd.services.gandi-ddns = {
        description = "Update public DNS records with the current IPv4 and IPv6 addresses";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        environment = {
          GANDI_DDNS_DOMAIN = "aheymans.xyz";
          GANDI_DDNS_NAMES = "home hermes m900.home mj11.home";
          # LAN clients reach Caddy's own IPv6 directly; the router has no IPv4 hairpin.
          GANDI_DDNS_AAAA_NAMES = "home hermes m900.home mj11.home";
          GANDI_DDNS_TTL = "300";
        };
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          LoadCredential = [ "gandi-token:/run/caddy-credentials/gandi-token" ];
          ExecStart = "${pkgs.python3}/bin/python3 ${./gandi_ddns.py}";
          TimeoutStartSec = "5min";
          NoNewPrivileges = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
        };
      };
      systemd.timers.gandi-ddns = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "1min";
          OnUnitActiveSec = "5min";
          RandomizedDelaySec = "30s";
          Unit = "gandi-ddns.service";
        };
      };

      system.stateVersion = lib.mkDefault "26.05";
    };
}
