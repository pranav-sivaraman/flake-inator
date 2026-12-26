{ inputs, ... }: {
  flake.modules.nixos.sops =
    { ... }:
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      sops = {
        defaultSopsFile = ../../secrets/common.yaml;
        age.keyFile = "/var/lib/sops-nix/pq-key.txt";
      };
    };
}
