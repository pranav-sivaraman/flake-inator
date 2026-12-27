{ inputs, ... }:
let
  meta = inputs.nixhelm.chartsMetadata.jetstack.cert-manager;
in
{
  flake.nixidyModules.cert-manager =
    { ... }:
    let
      namespace = "cert-manager";
    in
    {
      applications.infrastructure.resources = {
        namespaces.${namespace} = { };

        ociRepositories.cert-manager = {
          metadata.namespace = namespace;
          spec = {
            interval = "1h";
            url = "oci://quay.io/jetstack/charts/cert-manager";
            ref.tag = meta.version;
          };
        };

        helmReleases.cert-manager = {
          metadata.namespace = namespace;
          spec = {
            releaseName = "cert-manager";
            interval = "1h";
            chartRef = {
              kind = "OCIRepository";
              name = "cert-manager";
            };
            values.crds.enabled = true;
          };
        };
      };
    };
}
