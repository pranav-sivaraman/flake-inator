{
  inputs,
  lib,
  config,
  ...
}:
let
  clusterConfig = config.cluster;

  mkFluxInstanceSpec =
    { sync }:
    {
      distribution = {
        version = "2.10.1";
        registry = "ghcr.io/fluxcd";
      };
    }
    // lib.optionalAttrs (sync.url != null) {
      sync = {
        kind = "OCIRepository";
        inherit (sync) url ref path;
      }
      // lib.optionalAttrs (sync.pullSecret != null) {
        inherit (sync) pullSecret;
      };
    };
in
{
  flake.modules.nixos.k3s-flux =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      isServer = config.services.k3s.role == "server";
      bootstrap = import ./_bootstrap.nix { inherit pkgs lib; };

      fluxOperatorChart =
        (inputs.nixhelm.charts { inherit pkgs; })."controlplaneio-fluxcd"."flux-operator";
    in
    {
      config = lib.mkIf isServer {
        system.services.k3s-bootstrap-flux = bootstrap.mkK3sBootstrap {
          name = "k3s-bootstrap-flux";
          description = "Bootstrap Flux Operator and FluxInstance";
          namespace = "flux-system";
          release = "flux-operator";
          guard = "deployment flux-operator";
          after = [ "k3s-bootstrap-cilium.service" ];
          requires = [ "k3s-bootstrap-cilium.service" ];
          configData = {
            chart.source = fluxOperatorChart;
            "flux-instance.yaml".text = lib.generators.toYAML { } {
              apiVersion = "fluxcd.controlplane.io/v1";
              kind = "FluxInstance";
              metadata = {
                name = "flux";
                namespace = "flux-system";
              };
              spec = mkFluxInstanceSpec { inherit (clusterConfig) sync; };
            };
          };
          script = { paths }: ''
            helm install flux-operator "${paths.chart}" \
              --namespace flux-system \
              --create-namespace \
              --wait \
              --timeout 300s

            kubectl wait --for=condition=Established \
              crd/fluxinstances.fluxcd.controlplane.io --timeout=300s
            kubectl -n flux-system wait deployment/flux-operator \
              --for=condition=Available --timeout=300s

            instance=$(kubectl -n flux-system get fluxinstance flux --ignore-not-found -o name) || exit 1
            if [ -z "$instance" ]; then
              kubectl apply -f "${paths."flux-instance.yaml"}"
            fi

            kubectl -n flux-system wait fluxinstance/flux \
              --for=condition=Ready --timeout=300s
          '';
        };
      };
    };

  flake.nixidyModules.flux =
    { cluster, ... }:
    let
      meta = inputs.nixhelm.chartsMetadata."controlplaneio-fluxcd"."flux-operator";
    in
    {
      applications.infrastructure = {
        namespace = "flux-system";
        output.path = "infrastructure/controllers";
        resources = {
          ociRepositories."flux-operator-chart".spec = {
            interval = "1h";
            url = "${meta.repo}/${meta.chart}";
            ref.tag = meta.version;
          };
          helmReleases."flux-operator".spec = {
            releaseName = "flux-operator";
            targetNamespace = "flux-system";
            storageNamespace = "flux-system";
            interval = "1h";
            chartRef = {
              kind = "OCIRepository";
              name = "flux-operator-chart";
            };
          };
        };
      };

      applications.cluster = {
        namespace = "flux-system";
        output.path = "clusters/prod";
        resources = {
          fluxInstances.flux.spec = mkFluxInstanceSpec { inherit (cluster) sync; };

          kustomizations.infrastructure.spec = {
            interval = "5m";
            prune = true;
            wait = true;
            sourceRef = {
              kind = "OCIRepository";
              name = "flux-system";
            };
            path = "./infrastructure";
          };

          kustomizations.apps.spec = {
            interval = "5m";
            prune = true;
            wait = true;
            sourceRef = {
              kind = "OCIRepository";
              name = "flux-system";
            };
            path = "./apps";
            dependsOn = [ { name = "infrastructure"; } ];
          };
        };
      };
    };
}
