{ inputs, ... }:
let
  meta = inputs.nixhelm.chartsMetadata.openebs.zfs-localpv;
in
{
  flake.nixidyModules.openebs-zfs =
    { cluster, ... }:
    {
      applications.openebs-zfs = {
        namespace = "openebs";
        createNamespace = true;
        output.path = "infrastructure/controllers";
        resources = {
          helmRepositories.openebs.spec = {
            interval = "1h";
            url = meta.repo;
          };

          helmReleases.openebs-zfs.spec = {
            releaseName = "openebs-zfs";
            targetNamespace = "openebs";
            storageNamespace = "openebs";
            interval = "1h";
            chart.spec = {
              inherit (meta) chart;
              inherit (meta) version;
              interval = "1h";
              sourceRef = {
                kind = "HelmRepository";
                name = "openebs";
              };
            };
            values = {
              analytics.enabled = false;
              zfs.bin = "/run/current-system/sw/bin/zfs";
              zfsNode.kubeletDir = cluster.kubeletDir;
            };
          };
        };
      };
    };
}
