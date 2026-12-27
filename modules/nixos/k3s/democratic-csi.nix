_: {
  flake.modules.nixos.k3s-democratic-csi-server = {
    services.nfs.server.enable = true;

    # ZFS writes its dynamic exports here; /etc is immutable.
    environment.etc."exports.d/.keep".text = "";
    preservation.preserveAt."/state".directories = [ "/etc/exports.d" ];

    networking.firewall.allowedTCPPorts = [ 2049 ]; # NFSv4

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
