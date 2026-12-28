{ self, ... }:
{
  flake.nixidyModules.cloudnative-pg =
    { charts, ... }:
    let
      namespace = "cnpg-system";
    in
    {
      applications.infrastructure.resources = {
        namespaces.${namespace} = { };

        helmReleases.cloudnative-pg = self.lib.mkHelmRelease {
          chart = charts.cloudnative-pg;
          inherit namespace;

          spec = {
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
