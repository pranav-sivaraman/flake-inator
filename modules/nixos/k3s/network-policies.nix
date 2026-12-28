{ ... }:
{
  flake.nixidyModules.network-policies =
    { ... }:
    {
      applications.infrastructure.resources = {
        # See https://docs.k3s.io/security/hardening-guide#networkpolicies
        networkPolicies.kube-system-intra-namespace = {
          metadata.namespace = "kube-system";
          spec = {
            podSelector = { };
            ingress = [
              {
                from = [
                  {
                    namespaceSelector.matchLabels."kubernetes.io/metadata.name" = "kube-system";
                  }
                ];
              }
            ];
          };
        };

        # See https://docs.k3s.io/security/hardening-guide#networkpolicies
        networkPolicies.kube-system-allow-dns = {
          metadata.namespace = "kube-system";
          spec = {
            ingress = [
              {
                ports = [
                  {
                    protocol = "UDP";
                    port = 53;
                  }
                  {
                    protocol = "TCP";
                    port = 53;
                  }
                ];
              }
            ];
            podSelector.matchLabels."k8s-app" = "kube-dns";
            policyTypes = [ "Ingress" ];
          };
        };

        # See https://docs.k3s.io/security/hardening-guide#networkpolicies
        networkPolicies.kube-system-allow-metrics-server = {
          metadata.namespace = "kube-system";
          spec = {
            podSelector.matchLabels."k8s-app" = "metrics-server";
            policyTypes = [ "Ingress" ];
            ingress = [
              {
                ports = [
                  {
                    protocol = "TCP";
                    port = 443;
                  }
                ];
              }
            ];
          };
        };
      };
    };
}
