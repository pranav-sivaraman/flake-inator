{ inputs, ... }:
let
  meta = inputs.nixhelm.chartsMetadata.openebs.zfs-localpv;
in
{
  flake.nixidyModules.openebs-zfs =
    { cluster, ... }:
    let
      namespace = "openebs";
    in
    {
      applications.infrastructure.resources = {
        namespaces.${namespace}.metadata.annotations.
          "argocd.argoproj.io/sync-options" = "Prune=false";

        helmRepositories.openebs = {
          metadata.namespace = namespace;
          spec = {
            interval = "1h";
            url = meta.repo;
          };
        };

        helmReleases.openebs-zfs = {
          metadata.namespace = namespace;
          spec = {
            releaseName = "openebs-zfs";
            targetNamespace = namespace;
            storageNamespace = namespace;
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
