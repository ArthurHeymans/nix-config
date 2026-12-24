{ pkgs, ... }:
{
  imports = [ ./flashing.nix ];

  # Desktop/development packages shared by laptop and workstation systems.
  environment.systemPackages = with pkgs; [
    acpi
    acpica-tools
    brightnessctl
    coreboot-utils
    deadnix
    em100
    gnupg
    haveged
    hdparm
    linux-wifi-hotspot
    nil
    nix-output-monitor
    nixfmt
    parted
    psmisc
    statix
    wavemon
    # The v0.5 tag moved by one README-only commit. Remove after nixpkgs#603196 lands in unstable.
    (wifi-qr.overrideAttrs (old: {
      src =
        if (old.src.hash or null) == "sha256-lwQWAPoS+NWCXrG40yjNsp90TiGFp9fJiszV2iaykRQ=" then
          old.src.override { hash = "sha256-CdWTcijTJ8J/mnbExx2+YZFAeqfefiIpavYsNQRUUFQ="; }
        else
          old.src;
    }))
    zellij
  ];

  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  programs.nix-ld.enable = true;
}
