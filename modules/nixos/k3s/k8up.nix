{ self, ... }:
{
  flake.nixidyModules.k8up =
    {
      charts,
      generators,
      lib,
      ...
    }:
    let
      chart = charts.k8up;
      namespace = "k8up";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "k8up";
          namePrefix = "k8up";
          inherit chart;
        })
      ];

      applications.infrastructure.resources = lib.mkMerge [
        (self.lib.mkHTTPRepository { inherit chart namespace; })
        {
          namespaces.${namespace}.metadata.labels = {
            "pod-security.kubernetes.io/enforce" = "restricted";
            "pod-security.kubernetes.io/audit" = "restricted";
            "pod-security.kubernetes.io/warn" = "restricted";
          };

          helmReleases.k8up = self.lib.mkHelmRelease {
            inherit chart namespace;

            spec = {
              install.crds = "CreateReplace";
              upgrade.crds = "CreateReplace";
              values = {
                k8up.skipWithoutAnnotation = true;
                podSecurityContext = self.lib.security.pod;
                securityContext = self.lib.security.container;
              };
            };
          };
        }
      ];
    };
}
