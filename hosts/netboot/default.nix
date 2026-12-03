{
  config,
  modulesPath,
  pkgs,
  username,
  ...
}:
{
  imports = [
    "${modulesPath}/installer/netboot/netboot-minimal.nix"
    ../../modules/flashing.nix
    ../../modules/udev.nix
    ../../users/${username}/nixos.nix
  ];

  networking = {
    hostName = "nixos-netboot";
    useNetworkd = true;
    useDHCP = false;
  };

  systemd.network = {
    enable = true;
    networks."10-lan" = {
      matchConfig.Type = "ether";
      networkConfig.DHCP = "yes";
    };
  };

  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200n8"
  ];

  netboot.squashfsCompression = "zstd -Xcompression-level 6";

  # Keep the netboot image lean.
  documentation.enable = false;

  time.timeZone = "Europe/Brussels";

  users.groups.plugdev = { };
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "dialout"
      "plugdev"
    ];
  };
  users.users.root.openssh.authorizedKeys.keys =
    config.users.users.${username}.openssh.authorizedKeys.keys;

  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  environment.systemPackages = with pkgs; [
    # Core CLI & diagnostics
    btrfs-progs
    cryptsetup
    curl
    dosfstools
    e2fsprogs
    ethtool
    fd
    git
    gptfdisk
    htop
    iperf3
    jq
    lsof
    mtr
    parted
    python3
    ripgrep
    rsync
    strace
    tcpdump
    tmux
    vim
    wget

    # Firmware, hardware & serial tools (flashprog + rflasher come from modules/flashing.nix)
    acpica-tools
    dmidecode
    efibootmgr
    efitools
    flashrom
    fwupd
    hdparm
    i2c-tools
    iotools
    ipmitool
    lm_sensors
    minicom
    msr-tools
    mtdutils
    nvme-cli
    pciutils
    picocom
    sbsigntool
    smartmontools
    tio
    usbutils
  ];

  system.stateVersion = "26.05";
}
