{ self, ... }:
let
  storage = self.nixosConfigurations.agentn.config;
  storageHost = storage.networking.primaryIPv4Address;
  storageNode = storage.networking.hostName;

  name = "democratic-csi";
  namespace = name;
  datasetParent = "safe/persist/nfs";
  snapshotParent = "safe/persist/nfs-snapshots";
  nfsMount = "/srv/nfs";
  snapshotMount = "/var/lib/democratic-csi/snapshots";
  driverName = "org.democratic-csi.nfs";
  driverImage = {
    # Chart default registry is ghcr.io/democratic-csi/democratic-csi.
    tag = "v1.9.5";
  };
  hostRootVolume = "host-root";
in
{
  flake.modules.nixos.k3s-democratic-csi-server = {
    services.nfs.server.enable = true;

    # ZFS writes its dynamic exports here; /etc is immutable.
    environment.etc."exports.d/.keep".text = "";
    preservation.preserveAt."/state".directories = [ "/etc/exports.d" ];

    networking.firewall.allowedTCPPorts = [ 2049 ]; # NFSv4

    # Only CSI-created children mount; the parents supply their paths.
    disko.devices.zpool.rpool.datasets = {
      "${datasetParent}" = {
        type = "zfs_fs";
        options = {
          mountpoint = nfsMount;
          canmount = "off";
        };
      };
      "${snapshotParent}" = {
        type = "zfs_fs";
        options = {
          mountpoint = snapshotMount;
          canmount = "off";
        };
      };
    };
  };

  flake.nixidyModules.democratic-csi =
    { cluster, ... }:
    {
      applications.infrastructure.resources = {
        namespaces.${namespace} = { };

        helmRepositories.${name} = {
          metadata.namespace = namespace;
          spec = {
            interval = "1h";
            url = "https://democratic-csi.github.io/charts/";
          };
        };

        storageClasses.zfs-nfs = {
          provisioner = driverName;
          reclaimPolicy = "Retain";
          volumeBindingMode = "Immediate";
          allowVolumeExpansion = true;
          parameters.fsType = "nfs";
          mountOptions = [
            "nfsvers=4.1"
            "hard"
            "noatime"
          ];
        };

        helmReleases.${name} = {
          metadata.namespace = namespace;
          spec = {
            releaseName = name;
            targetNamespace = namespace;
            storageNamespace = namespace;
            interval = "1h";
            chart.spec = {
              chart = name;
              version = "0.15.1";
              interval = "1h";
              sourceRef = {
                kind = "HelmRepository";
                name = name;
              };
            };
            values = {
              csiDriver = {
                name = driverName;
                fsGroupPolicy = "File";
              };
              driver.config = {
                driver = "zfs-generic-nfs";
                zfs = {
                  cli.paths = {
                    zfs = "/usr/local/bin/zfs";
                    zpool = "/usr/local/bin/zpool";
                  };
                  datasetParentName = "rpool/${datasetParent}";
                  detachedSnapshotsDatasetParentName = "rpool/${snapshotParent}";
                  datasetEnableQuotas = true;
                  datasetPermissionsMode = "0777";
                  datasetPermissionsUser = 0;
                  datasetPermissionsGroup = 0;
                };
                nfs = {
                  shareHost = storageHost;
                  shareStrategy = "setDatasetProperties";
                  shareStrategySetDatasetProperties.properties.sharenfs =
                    "rw,no_subtree_check,no_root_squash";
                };
              };
              controller = {
                nodeSelector."kubernetes.io/hostname" = storageNode;
                externalSnapshotter.enabled = false;
                driver = {
                  image = driverImage;
                  securityContext.privileged = true;
                  extraVolumeMounts = [
                    {
                      name = hostRootVolume;
                      mountPath = "/host";
                      mountPropagation = "Bidirectional";
                    }
                    {
                      name = "nfs-root";
                      mountPath = nfsMount;
                      mountPropagation = "HostToContainer";
                    }
                    {
                      name = "nfs-snapshots";
                      mountPath = snapshotMount;
                      mountPropagation = "HostToContainer";
                    }
                  ];
                };
                extraVolumes = [
                  {
                    name = hostRootVolume;
                    hostPath = {
                      path = "/";
                      type = "Directory";
                    };
                  }
                  {
                    name = "nfs-root";
                    hostPath = {
                      path = nfsMount;
                      type = "DirectoryOrCreate";
                    };
                  }
                  {
                    name = "nfs-snapshots";
                    hostPath = {
                      path = snapshotMount;
                      type = "DirectoryOrCreate";
                    };
                  }
                ];
              };
              node = {
                driver.image = driverImage;
                kubeletHostPath = cluster.kubeletDir;
              };
            };
          };
        };
      };
    };
}
