{ username, ... }:
{
  imports = [
    ../../modules/system.nix
    ./hardware-configuration.nix
  ];

  # Use GRUB instead of systemd-boot. Keep a BIOS GRUB install on the disk
  # for SeaBIOS boots, but let UEFI installs update Boot####/BootOrder for
  # CrabEFI instead of relying on the removable fallback path.
  boot.loader.custom = {
    bootloader = "grub";
    grubDevice = "/dev/disk/by-path/pci-0000:00:1f.2-ata-3.0";
    grubGfxMode = "1366x768";
    grubEfiInstallAsRemovable = false;
  };

  # Pass TRIM through LUKS and skip kcryptd workqueues on SSD; merge
  # noatime and fast zstd compression into the generated root subvol options.
  boot.initrd.luks.devices = {
    "luks0" = {
      allowDiscards = true;
      bypassWorkqueues = true;
    };
    "luks1" = {
      allowDiscards = true;
      bypassWorkqueues = true;
    };
  };
  fileSystems."/".options = [
    "noatime"
    "compress=zstd:1"
  ];

  system.stateVersion = "24.05";
  home-manager.users.${username}.home.stateVersion = "24.11";
}
