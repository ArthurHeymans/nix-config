{ inputs, ... }:
{
  imports = [
    inputs.sops-nix.nixosModules.sops
  ];

  sops = {
    age.sshKeyPaths = [ "/home/arthur/.ssh/id_ed25519" ];
    secrets.nix_serve_private_key = {
      sopsFile = ../secrets/nix-serve-key.yaml;
      mode = "0400";
    };
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [ "/run/secrets/nix_serve_private_key" ];
    settings = {
      bind = "0.0.0.0:5000";
      priority = 30;
    };
  };

  networking.firewall.allowedTCPPorts = [ 5000 ];
}
