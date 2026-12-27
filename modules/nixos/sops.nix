{ inputs, ... }: {
  flake.modules.nixos.sops =
    { ... }:
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      # The age key lives outside the rolled-back root.
      disko.devices.zpool.rpool.datasets."safe/persist/sops-nix" = {
        type = "zfs_fs";
        mountpoint = "/var/lib/sops-nix";
      };

      sops = {
        defaultSopsFile = ../../secrets/common.yaml;
        age.keyFile = "/var/lib/sops-nix/pq-key.txt";
      };
    };
}
