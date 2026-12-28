{ self, ... }:
let
  kubePool = "rpool/safe/persist/kubernetes";
in
{
  flake.nixidyModules.openebs-zfs =
    {
      charts,
      cluster,
      lib,
      ...
    }:
    let
      namespace = "openebs";
    in
    {
      applications.infrastructure.resources = lib.mkMerge [
        (self.lib.mkHTTPRepository {
          chart = charts.openebs-zfs;
          inherit namespace;
        })
        {
          namespaces.${namespace}.metadata.annotations."argocd.argoproj.io/sync-options" = "Prune=false";

          # Default StorageClass: volumes are kept when the PVC is deleted.
          storageClasses.openebs-zfspv = {
            metadata = {
              name = "openebs-zfspv";
              annotations."storageclass.kubernetes.io/is-default-class" = "true";
            };
            provisioner = "zfs.csi.openebs.io";
            reclaimPolicy = "Retain";
            volumeBindingMode = "WaitForFirstConsumer";
            allowVolumeExpansion = true;
            parameters = {
              poolname = kubePool;
              fstype = "zfs";
              shared = "yes";
            };
          };

          # Disposable volumes (polling dirs, caches): delete with the PVC.
          storageClasses.openebs-zfspv-scribble = {
            metadata = {
              name = "openebs-zfspv-scribble";
            };
            provisioner = "zfs.csi.openebs.io";
            reclaimPolicy = "Delete";
            volumeBindingMode = "WaitForFirstConsumer";
            allowVolumeExpansion = true;
            parameters = {
              poolname = kubePool;
              fstype = "zfs";
              shared = "yes";
            };
          };

          helmReleases.openebs-zfs = self.lib.mkHelmRelease {
            chart = charts.openebs-zfs;
            inherit namespace;

            spec.values = {
              analytics.enabled = false;
              zfs.bin = "/run/current-system/sw/bin/zfs";
              zfsNode.kubeletDir = cluster.kubeletDir;
            };
          };
        }
      ];
    };

  # ZFS local-PV volumes backed by OpenEBS.
  flake.modules.nixos.k3s-openebs-zfs = {
    disko.devices.zpool.rpool.datasets."safe/persist/kubernetes" = {
      type = "zfs_fs";
      mountpoint = null;
    };
  };
}
