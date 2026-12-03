{ ... }: {
  imports = [
    ./caddy.nix
    ./coding.nix
    ./hermes.nix
    ./home-assistant.nix
    ./soju.nix
    ./syncthing.nix
  ];

  sops = {
    age = {
      keyFile = "/var/lib/sops-nix/age/keys-pq.txt";
      sshKeyPaths = [ ];
    };
    gnupg.sshKeyPaths = [ ];
  };
}
