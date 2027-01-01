{ self, ... }:
{
  flake.nixidyModules.cert-manager =
    { charts, generators, ... }:
    let
      namespace = "cert-manager";
      domain = "praarthana.space";
      issuer = "letsencrypt-production";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "cert-manager";
          chart = charts.cert-manager;
          values.crds.enabled = true;
        })
      ];

      applications.secrets.extraRawYamls = [
        "${self}/secrets/cluster-cert-manager.yaml"
      ];

      applications.infrastructure.resources = {
        namespaces.${namespace}.metadata.labels = {
          "pod-security.kubernetes.io/enforce" = "restricted";
          "pod-security.kubernetes.io/audit" = "restricted";
          "pod-security.kubernetes.io/warn" = "restricted";
        };

        helmReleases.cert-manager = self.lib.mkHelmRelease {
          chart = charts.cert-manager;
          inherit namespace;

          spec.values.crds.enabled = true;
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
                  name = "cert-manager-secrets";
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
