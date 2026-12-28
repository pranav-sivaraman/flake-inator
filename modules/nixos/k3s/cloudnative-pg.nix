{ self, ... }:
{
  flake.nixidyModules.cloudnative-pg =
    { charts, generators, ... }:
    let
      chart = charts.cloudnative-pg;
      namespace = "cnpg-system";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "cloudnative-pg";
          namePrefix = "cnpg";
          inherit chart;
          values.crds.create = true;
        })
      ];

      applications.infrastructure.resources = {
        namespaces.${namespace} = { };

        helmReleases.cloudnative-pg = self.lib.mkHelmRelease {
          inherit chart namespace;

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
