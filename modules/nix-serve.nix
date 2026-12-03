{ inputs, ... }:
{
  imports = [
    inputs.sops-nix.nixosModules.sops
  ];

  sops = {
    age = {
      keyFile = "/var/lib/sops-nix/age/keys-pq.txt";
      sshKeyPaths = [ ];
    };
    gnupg.sshKeyPaths = [ ];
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
