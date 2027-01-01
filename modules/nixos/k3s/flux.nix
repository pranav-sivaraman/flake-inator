{
  inputs,
  self,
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
      k3sServerSopsFile = "${self}/secrets/k3s-server.yaml";

      fluxOperatorChart =
        (inputs.nixidy.packages.${pkgs.stdenv.hostPlatform.system}.mkChartAttrs "${self}/charts")
        ."flux-operator";
    in
    {
      config = lib.mkIf isServer {
        sops.secrets."ghcr/dockerconfigjson" = {
          sopsFile = k3sServerSopsFile;
        };
        sops.secrets."flux/ageKey" = {
          sopsFile = k3sServerSopsFile;
        };

        systemd.services.k3s-secrets = {
          description = "Reconcile Kubernetes secrets from sops-nix";
          after = [ "k3s.service" ];
          wants = [ "k3s.service" ];
          wantedBy = [ "multi-user.target" ];
          environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
          restartTriggers = [ k3sServerSopsFile ];
          path = [
            pkgs.kubectl
            pkgs.coreutils
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = false;
            Restart = "on-failure";
            RestartSec = 5;
          };
          script = ''
            set -euo pipefail

            for _ in $(seq 1 60); do
              if kubectl get nodes >/dev/null 2>&1; then
                break
              fi
              sleep 2
            done
            kubectl get nodes >/dev/null

            kubectl create namespace flux-system \
              --dry-run=client -o yaml | kubectl apply -f -

            kubectl -n flux-system create secret docker-registry ghcr-auth \
              --from-file=.dockerconfigjson=${config.sops.secrets."ghcr/dockerconfigjson".path} \
              --dry-run=client -o yaml | kubectl apply -f -

            kubectl -n flux-system create secret generic sops-age \
              --from-file=identity.agekey=${config.sops.secrets."flux/ageKey".path} \
              --dry-run=client -o yaml | kubectl apply -f -
          '';
        };

        systemd.timers.k3s-secrets = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "1min";
            OnUnitActiveSec = "1h";
            Unit = "k3s-secrets.service";
          };
        };

        system.services.k3s-bootstrap-flux = bootstrap.mkK3sBootstrap {
          name = "k3s-bootstrap-flux";
          description = "Bootstrap Flux Operator and FluxInstance";
          namespace = "flux-system";
          release = "flux-operator";
          guard = "deployment flux-operator";
          after = [
            "k3s-bootstrap-cilium.service"
            "k3s-secrets.service"
          ];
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
    {
      charts,
      cluster,
      config,
      generators,
      lib,
      ...
    }:
    let
      hasApps = lib.any (app: app.output.path == "apps" || lib.hasPrefix "apps/" app.output.path) (
        builtins.attrValues config.applications
      );
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "flux-operator";
          chart = charts.flux-operator;
        })
        (generators.fromChartCRDModule {
          name = "fluxcd";
          chart = charts.flux2;
        })
      ];

      applications.secrets = {
        namespace = "flux-system";
        output.path = "secrets";
      };

      applications.infrastructure.resources = {
        namespaces.flux-system.metadata.labels = {
          "pod-security.kubernetes.io/enforce" = "restricted";
          "pod-security.kubernetes.io/audit" = "restricted";
          "pod-security.kubernetes.io/warn" = "restricted";
        };

        helmReleases."flux-operator" = self.lib.mkHelmRelease {
          chart = charts.flux-operator;
          namespace = "flux-system";
        };
      };

      applications.cluster.resources = {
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

        kustomizations.secrets.spec = {
          interval = "5m";
          prune = false;
          wait = true;
          sourceRef = {
            kind = "OCIRepository";
            name = "flux-system";
          };
          path = "./secrets";
          decryption = {
            provider = "sops";
            secretRef.name = "sops-age";
          };
        };

        kustomizations.apps = lib.mkIf hasApps {
          spec = {
            interval = "5m";
            prune = true;
            wait = true;
            sourceRef = {
              kind = "OCIRepository";
              name = "flux-system";
            };
            path = "./apps";
            dependsOn = [
              { name = "infrastructure"; }
              { name = "secrets"; }
            ];
          };
        };
      };
    };
}
