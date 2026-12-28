_: {
  flake.nixidyModules.gateway-api =
    {
      cluster,
      config,
      pkgs,
      generators,
      ...
    }:
    let
      wildcard = config.applications.gateway-tls.resources.certificates.wildcard.spec;
      hostname = builtins.head wildcard.dnsNames;
      gatewayApi = {
        src = pkgs.fetchFromGitHub {
          owner = "kubernetes-sigs";
          repo = "gateway-api";
          tag = "v1.6.3";
          hash = "sha256-A+qBwg2fyY+1Is033LiOUgnvm3d5QxI2m2lrc+Y3M8g=";
        };
        crdFiles = map (name: "config/crd/standard/gateway.networking.k8s.io_${name}.yaml") [
          "gatewayclasses"
          "gateways"
          "httproutes"
          "grpcroutes"
          "referencegrants"
          "backendtlspolicies"
          "tlsroutes"
        ];
      };
    in
    {
      nixidy.applicationImports = [
        (generators.fromCRDModule (gatewayApi // { name = "gateway-api"; }))
      ];

      applications.infrastructure = {
        # TODO: When upgrading to K3s 1.37+, let K3s install the Gateway API CRDs:
        # - Check that gatewayApi's version matches K3s's CRDs and update if needed.
        # - Upgrade K3s and verify the CRDs are established and managed by K3s's
        #   gateway-api-crd installation.
        # - Remove `objects` and `protect-gateway-crds` below; keep type generation.
        # Never manually delete the CRDs: this also deletes Gateways and HTTPRoutes.
        objects = generators.crdObjects gatewayApi;

        objectTransforms.protect-gateway-crds = {
          match =
            obj: obj.kind == "CustomResourceDefinition" && obj.spec.group == "gateway.networking.k8s.io";
          update = _: {
            metadata.annotations."kustomize.toolkit.fluxcd.io/prune" = "disabled";
          };
        };

        resources = {
          namespaces.gateway.metadata.labels = {
            "pod-security.kubernetes.io/enforce" = "restricted";
            "pod-security.kubernetes.io/audit" = "restricted";
            "pod-security.kubernetes.io/warn" = "restricted";
          };

          httpRoutes.redirect-to-https = {
            metadata.namespace = "gateway";
            spec = {
              parentRefs = [
                {
                  name = "shared";
                  sectionName = "http";
                }
              ];
              rules = [
                {
                  filters = [
                    {
                      type = "RequestRedirect";
                      requestRedirect = {
                        scheme = "https";
                        statusCode = 308;
                      };
                    }
                  ];
                }
              ];
            };
          };

          gateways.shared = {
            metadata.namespace = "gateway";
            spec = {
              gatewayClassName = "cilium";
              addresses = [
                {
                  type = "IPAddress";
                  value = cluster.gatewayIP;
                }
              ];
              listeners = [
                {
                  name = "http";
                  protocol = "HTTP";
                  port = 80;
                  inherit hostname;
                  # Only the gateway namespace can attach routes on plaintext HTTP.
                  allowedRoutes.namespaces.from = "Same";
                }
                {
                  name = "https";
                  protocol = "HTTPS";
                  port = 443;
                  inherit hostname;
                  allowedRoutes.namespaces.from = "All";
                  tls = {
                    mode = "Terminate";
                    certificateRefs = [
                      {
                        kind = "Secret";
                        name = wildcard.secretName;
                      }
                    ];
                  };
                }
              ];
            };
          };
        };
      };
    };
}
