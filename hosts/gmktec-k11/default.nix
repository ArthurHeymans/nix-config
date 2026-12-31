{
  config,
  pkgs,
  inputs,
  username,
  ...
}:
let
  gpuUnlock = config.boot.kernelPackages.callPackage ../../packages/gpu-unlock.nix { };
in
{
  imports = [
    ../../modules/system.nix
    ../../modules/nix-serve.nix
    ../../modules/openrgb.nix
    ./hardware-configuration.nix
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.hermes-voice.nixosModules.localStt
  ];

  services.hermes-local-stt.enable = true;

  networking.networkmanager = {
    # Do not let NetworkManager auto-create a competing standalone DHCP
    # profile for eno1; eno1 should be a port of br0 instead.
    settings.main.no-auto-default = "*";

    ensureProfiles.profiles = {
      br0 = {
        connection = {
          id = "br0";
          type = "bridge";
          interface-name = "br0";
          autoconnect = true;
          autoconnect-priority = 100;
          autoconnect-slaves = 1;
        };
        ipv4.method = "auto";
        ipv6.method = "auto";
        bridge = {
          mac-address = "c8:ff:bf:01:c7:4d";
          stp = false;
        };
      };

      "br0-eno1" = {
        connection = {
          id = "br0-eno1";
          type = "ethernet";
          interface-name = "eno1";
          master = "br0";
          slave-type = "bridge";
          autoconnect = true;
          autoconnect-priority = 100;
        };
      };
    };
  };

  # Without allowDiscards, dm-crypt drops TRIM, so btrfs async discard and
  # fstrim never reach the NVMe; the drive then treats every block ever
  # written as live and write latency collapses under build churn.
  # bypassWorkqueues skips the kcryptd queues, which only add latency on NVMe.
  boot.initrd.luks.devices."luks-18ccb6e0-1d50-4657-8f24-905bfeef5d98" = {
    allowDiscards = true;
    bypassWorkqueues = true;
  };
  # Merged into the generated "subvol=@" options.
  fileSystems."/".options = [
    "noatime"
    "compress=zstd:1"
  ];

  environment.systemPackages = [
    pkgs.sbctl
  ];

  services.hardware.openrgb.motherboard = "amd";

  # RTX 3090 (Ampere). Use NVIDIA's open kernel modules with the
  # proprietary userspace driver.
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true;
    powerManagement.finegrained = false;
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  # Unlock the RTX 3090 before NVIDIA claims it, including early initrd loads.
  boot.extraModulePackages = [ gpuUnlock ];
  hardware.firmware = [ gpuUnlock.firmware ];
  boot.kernelParams = [ "gpu_unlock.targets=all" ];

  # NVIDIA is compute-only on this host (display runs on the iGPU), so the
  # unlock happens in stage 2: udev is blocked from binding nvidia, and the
  # gpu-unlock service modprobes gpu_unlock first, NVIDIA second. Keeping
  # gpu_unlock out of the initrd keeps the GSP firmware out of it too.
  boot.blacklistedKernelModules = [ "nvidia" ];
  systemd.services.gpu-unlock = {
    description = "Unlock GeForce tensor cores before loading NVIDIA";
    wantedBy = [ "multi-user.target" ];
    before = [
      "nvidia-persistenced.service"
      "openrgb.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      # modprobe resolves modules for the running kernel. When a switch
      # lands on a generation whose kernel (or gpu_unlock build) is not the
      # booted one, skip until reboot instead of failing the switch.
      ExecCondition = "${pkgs.kmod}/bin/modprobe --dry-run gpu_unlock";
      ExecStart = [
        "${pkgs.kmod}/bin/modprobe gpu_unlock"
        "${pkgs.kmod}/bin/modprobe nvidia"
      ];
      RemainAfterExit = true;
    };
  };

  # lanzaboote replaces systemd
  boot.loader.custom.bootloader = "none";

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
  };

  system.stateVersion = "24.05";
  home-manager.users.${username}.home.stateVersion = "24.11";
}
