{ inputs, ... }:
let
  meta = inputs.nixhelm.chartsMetadata.jetstack.cert-manager;
in
{
  flake.nixidyModules.cert-manager =
    { generators, pkgs, ... }:
    let
      namespace = "cert-manager";
      domain = "praarthana.space";
      issuer = "letsencrypt-production";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "cert-manager";
          chart = (inputs.nixhelm.charts { inherit pkgs; }).jetstack.cert-manager;
          values.crds.enabled = true;
          kindFilter = [
            "ClusterIssuer"
            "Certificate"
          ];
        })
      ];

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

      # Flux reconciles apps only after the controller and its CRDs are ready.
      applications.gateway-tls = {
        namespace = "gateway";
        output.path = "apps/gateway-tls";
        resources = {
          clusterIssuers.${issuer}.spec.acme = {
            server = "https://acme-v02.api.letsencrypt.org/directory";
            privateKeySecretRef.name = issuer;
            solvers = [
              {
                selector.dnsZones = [ domain ];
                dns01.cloudflare.apiTokenSecretRef = {
                  name = "cloudflare-api-token";
                  key = "api-token";
                };
              }
            ];
          };

          certificates.wildcard.spec = {
            secretName = "wildcard-tls";
            dnsNames = [ "*.${domain}" ];
            issuerRef = {
              kind = "ClusterIssuer";
              name = issuer;
            };
          };
        };
      };
    };
}
