_: {
  flake.modules.nixos.k3s-democratic-csi-server = {
    # Only CSI-created children mount; the parents supply their paths.
    disko.devices.zpool.rpool.datasets = {
      "safe/persist/nfs" = {
        type = "zfs_fs";
        options = {
          mountpoint = "/srv/nfs";
          canmount = "off";
        };
      };
      "safe/persist/nfs-snapshots" = {
        type = "zfs_fs";
        options = {
          mountpoint = "/var/lib/democratic-csi/snapshots";
          canmount = "off";
        };
      };
    };
  };
}
