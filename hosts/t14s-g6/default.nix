{ username, ... }:
{
  imports = [
    ../../modules/system.nix
    ./hardware-configuration.nix
  ];

  # Pass TRIM through LUKS and skip kcryptd workqueues on NVMe; merge
  # noatime and fast zstd compression into the generated root subvol options.
  boot.initrd.luks.devices."luks-cecd9ebc-2031-4aba-92d3-f6d39715a585" = {
    allowDiscards = true;
    bypassWorkqueues = true;
  };
  fileSystems."/".options = [
    "noatime"
    "compress=zstd:1"
  ];

  system.stateVersion = "24.05";
  home-manager.users.${username}.home.stateVersion = "24.11";
}
