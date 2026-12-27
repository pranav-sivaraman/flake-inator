{ inputs, ... }:
let
  meta = inputs.nixhelm.chartsMetadata.cloudnative-pg.cloudnative-pg;
in
{
  flake.nixidyModules.cloudnative-pg =
    { ... }:
    let
      namespace = "cnpg-system";
    in
    {
      applications.infrastructure.resources = {
        namespaces.${namespace} = { };

        helmRepositories.cloudnative-pg = {
          metadata.namespace = namespace;
          spec = {
            interval = "1h";
            url = meta.repo;
          };
        };

        helmReleases.cloudnative-pg = {
          metadata.namespace = namespace;
          spec = {
            releaseName = "cloudnative-pg";
            targetNamespace = namespace;
            storageNamespace = namespace;
            interval = "1h";
            chart.spec = {
              inherit (meta) chart version;
              interval = "1h";
              sourceRef = {
                kind = "HelmRepository";
                name = "cloudnative-pg";
              };
            };
            install.crds = "CreateReplace";
            upgrade.crds = "CreateReplace";
            values = {
              crds.create = true;
              config.clusterWide = true;
              monitoring.podMonitorEnabled = false;
            };
          };
        };
      };
    };
}
