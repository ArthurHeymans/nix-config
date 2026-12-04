{
  config,
  inputs,
  pkgs,
  username,
  ...
}:
let
  kernel = config.boot.kernelPackages.kernel;
  rtw89Debug = pkgs.stdenv.mkDerivation {
    pname = "rtw89-debug";
    version = kernel.version;
    src = kernel.src;

    nativeBuildInputs = kernel.moduleBuildDependencies;
    hardeningDisable = [ "pic" ];

    sourceRoot = "linux-${kernel.version}/drivers/net/wireless/realtek/rtw89";

    buildPhase = ''
            runHook preBuild
            cat >> Makefile <<'EOF'
      ccflags-y += -DCONFIG_RTW89_DEBUG -DCONFIG_RTW89_DEBUGFS -DCONFIG_RTW89_DEBUGMSG
      EOF
            make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
              M=$(pwd) \
              CONFIG_RTW89_CORE=m \
              CONFIG_RTW89_PCI=m \
              CONFIG_RTW89_8852B_COMMON=m \
              CONFIG_RTW89_8852B=m \
              CONFIG_RTW89_8852BE=m \
              CONFIG_RTW89_DEBUG=y \
              CONFIG_RTW89_DEBUGFS=y \
              CONFIG_RTW89_DEBUGMSG=y \
              -j$NIX_BUILD_CORES modules
            runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 *.ko -t $out/lib/modules/${kernel.modDirVersion}/updates/rtw89/
      runHook postInstall
    '';
  };
in
{
  imports = [
    ../../modules/server.nix
    ../../vms
    inputs.disko.nixosModules.disko
    inputs.microvm.nixosModules.host
    ./disk-config.nix
    ./hardware-configuration.nix
  ];

  boot.kernelModules = [ "vhost_net" ];
  boot.extraModulePackages = [ rtw89Debug ];

  networking = {
    useDHCP = false;
    useNetworkd = true;
  };

  system.stateVersion = "25.05";
  home-manager.users.${username}.home.stateVersion = "24.11";

  systemd.network = {
    enable = true;

    netdevs."10-br0".netdevConfig = {
      Name = "br0";
      Kind = "bridge";
    };

    networks = {
      "10-enp3s0" = {
        matchConfig.Name = "enp3s0";
        networkConfig.Bridge = "br0";
        linkConfig.RequiredForOnline = "enslaved";
      };

      "20-microvm-taps" = {
        matchConfig.Name = "vm-*";
        networkConfig.Bridge = "br0";
        linkConfig.RequiredForOnline = "enslaved";
      };

      "30-br0" = {
        matchConfig.Name = "br0";
        networkConfig = {
          Address = "192.168.0.5/24";
          Gateway = "192.168.0.1";
          DNS = [
            "192.168.0.1"
            "1.1.1.1"
          ];
        };
        linkConfig.RequiredForOnline = "routable";
      };
    };
  };
}
