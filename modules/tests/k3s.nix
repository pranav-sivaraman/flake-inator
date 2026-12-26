{ self, inputs, ... }:
{
  perSystem = { pkgs, ... }: {
    checks.k3s = pkgs.testers.runNixOSTest {
      imports = [ self.modules.nixosTest.k3s ];
    };

  };

  flake.modules.nixosTest.k3s =
    { hostPkgs, ... }:
    let
      tokenFile = hostPkgs.writeText "token" "test-token";

      podinfoModule = _: {
        applications.podinfo = {
          namespace = "podinfo";
          createNamespace = true;
          output.path = "apps";
          resources = {
            ociRepositories.podinfo-chart.spec = {
              interval = "1h";
              url = "oci://ghcr.io/stefanprodan/charts/podinfo";
              ref.tag = "6.11.0";
            };
            helmReleases.podinfo.spec = {
              releaseName = "podinfo";
              targetNamespace = "podinfo";
              storageNamespace = "podinfo";
              interval = "1h";
              chartRef = {
                kind = "OCIRepository";
                name = "podinfo-chart";
              };
              values = {
                replicaCount = 2;
                affinity.podAntiAffinity.requiredDuringSchedulingIgnoredDuringExecution = [
                  {
                    topologyKey = "kubernetes.io/hostname";
                    labelSelector.matchLabels."app.kubernetes.io/name" = "podinfo";
                  }
                ];
              };
            };
          };
        };
      };

      fluxInstancePatches = [
        {
          target.kind = "(OCIRepository|Bucket)";
          patch = ''
            - op: add
              path: /spec/insecure
              value: true
          '';
        }
      ];

      testOverrides = _: {
        nixidy.objectTransforms = {
          local-oci = {
            match.kind = "OCIRepository";
            update = old: {
              spec = old.spec // {
                url =
                  builtins.replaceStrings
                    [ "oci://quay.io/" "oci://ghcr.io/" ]
                    [ "oci://192.168.1.2:5000/" "oci://192.168.1.2:5000/" ]
                    old.spec.url;
                insecure = true;
              };
            };
          };
          cilium-api-host = {
            match = {
              kind = "HelmRelease";
              metadata.name = "cilium";
            };
            update = _: {
              spec.values.k8sServiceHost = "192.168.1.2";
            };
          };
          flux-instance = {
            match.kind = "FluxInstance";
            update = old: {
              spec = old.spec // {
                sync = {
                  kind = "OCIRepository";
                  url = "oci://192.168.1.2:5000/flake-inator-cluster";
                  ref = "prod";
                  path = "clusters/prod";
                };
                kustomize.patches = fluxInstancePatches;
              };
            };
          };
        };
      };

      common =
        { config, pkgs, ... }:
        let
          arch = pkgs.stdenv.hostPlatform.go.GOARCH;

          pullImage =
            {
              imageName,
              imageDigest,
              finalImageTag,
              hashes,
            }:
            pkgs.dockerTools.pullImage {
              inherit imageName imageDigest finalImageTag;
              hash = hashes.${arch};
            };

          ciliumImages = [
            (pullImage {
              imageName = "quay.io/cilium/cilium";
              imageDigest = "sha256:1c74d06a0214bb81b427a4b1f975834664348aad8519b0a1b070b90a0db6fee7";
              finalImageTag = "v1.20.6";
              hashes = {
                arm64 = "sha256-c2H1vYw1MdYqYjkRLooB04MWh4mJTk6eMSOWGnNtH8Q=";
                amd64 = "sha256-/gXMQsk4X+gl1dwb5i1taFVkTsYk9m2dq2tGU7Lg4I4=";
              };
            })
            (pullImage {
              imageName = "quay.io/cilium/operator-generic";
              imageDigest = "sha256:f921e4fa5085f5b9f4d58778e41abe523c67ddc06903968c28554506fb37ad6c";
              finalImageTag = "v1.20.6";
              hashes = {
                arm64 = "sha256-AbF9c5HIIVEzN0Sx1diplxEsNp79LT/K4pYF4zuMnyA=";
                amd64 = "sha256-UXjGu3pM6hrgiUSK2jIoX9y/II4Ex1/IGbapQ9u6pjc=";
              };
            })
            (pullImage {
              imageName = "quay.io/cilium/cilium-envoy";
              imageDigest = "sha256:1e8c95f83ea8b4837790e8277d0cacf585e8dfca29bcb0807967bc1a2c6e8411";
              finalImageTag = "v1.39.6-1797429936-be3ad306cce229ce1db92133f22896ce20ebaae8";
              hashes = {
                arm64 = "sha256-PKZRnm5ekEF4Ai7g7U2j9Q1e9bYxXmx9G7N7zpzkKyI=";
                amd64 = "sha256-Rgs4pNVSprCXxY6PIf0ZLHGbw1tpXJjOxDKGKsLryos=";
              };
            })
          ];

          fluxImages = [
            (pullImage {
              imageName = "ghcr.io/controlplaneio-fluxcd/flux-operator";
              imageDigest = "sha256:5621f0e4df2aa9864ca3419ab60a288d7ccc413d546e72d21eb29d037bc2c464";
              finalImageTag = "v0.65.0";
              hashes = {
                arm64 = "sha256-sfJTha3rHdSgG3yH4QuumL27NGooU/f+ie5JM5RRgIQ=";
                amd64 = "sha256-vRhgG85RT6B3Pd+tuJqd44YUFsQSOVDGyym0tt50vQQ=";
              };
            })
            (pullImage {
              imageName = "ghcr.io/fluxcd/source-controller";
              imageDigest = "sha256:1405a9e460833df9aff920664243c0df271f42be05e0bf38db31d2b7e9ebbaab";
              finalImageTag = "v1.10.2";
              hashes = {
                arm64 = "sha256-KXfyJwdVeXokTdMaMilVypVXKPfypwkL2XFuj5vx/ow=";
                amd64 = "sha256-pjQWTbWIlxnoa84NM5wvpE7v86u8GaaqvH5gg3nHuNI=";
              };
            })
            (pullImage {
              imageName = "ghcr.io/fluxcd/kustomize-controller";
              imageDigest = "sha256:e122808057ef0f6a3cb7fbd8e256b5a528d8a59f41d237f2d6664f54481c26d9";
              finalImageTag = "v1.10.2";
              hashes = {
                arm64 = "sha256-6xdgq2gLwRVQxjqj/F+AB+DhAKpMFTBFFWlXhH5gtTw=";
                amd64 = "sha256-4BGdBr2itT13blzLDyDVg7IGGjPahGNdnmk2HtAjA9I=";
              };
            })
            (pullImage {
              imageName = "ghcr.io/fluxcd/helm-controller";
              imageDigest = "sha256:cc944eff709767f9a4d22de6b52dfa330f872962465868ed7787320b056b84f8";
              finalImageTag = "v1.7.2";
              hashes = {
                arm64 = "sha256-7HcfGRBMiJNyqVvwZbd1/E0VtO8JHEPwyIEc74B//Y8=";
                amd64 = "sha256-zEyWIrUp/7iCk8AB2zriDCrPfHH2LCLTwxZcbSVFzAQ=";
              };
            })
            (pullImage {
              imageName = "ghcr.io/fluxcd/notification-controller";
              imageDigest = "sha256:229b0685768aec0adf7f0d9536890c93bcffc06b17336e1c1fdd4372c4c27dca";
              finalImageTag = "v1.10.1";
              hashes = {
                arm64 = "sha256-veZe0sGpmdG0KxYRQFSFICPZgU6lLtJxgUIGPSP9rdA=";
                amd64 = "sha256-OdCfg2BHVTGbLEmyQo7NYbQYCL+9Bw4WdWECFyxFALE=";
              };
            })

            (pullImage {
              imageName = "ghcr.io/stefanprodan/podinfo";
              imageDigest = "sha256:5b789251f4b35f4ac6319c48b57eb6d29356d67471404c5fd3733db2eb8c11cf";
              finalImageTag = "6.11.0";
              hashes = {
                arm64 = "sha256-quTDu3Mx7ego45ZCoftVB8YTjtc/XXNm0RzwzH4/d4w=";
                amd64 = "sha256-t5yqW03zGTYb/kEPPT/poDc7+mrtTov3SQ1gB3H48sE=";
              };
            })
          ];
        in
        {
          imports = [
            self.modules.nixos.networking
            self.modules.nixos.preservation
            self.modules.nixos.k3s
            self.modules.nixos.init
          ];

          systemd.services.sops-install-secrets.enable = false;

          virtualisation = {
            memorySize = 6144;
            cores = 4;
            diskSize = 8192;
          };

          services.k3s = {
            nodeIP = config.networking.primaryIPAddress;
            images = ciliumImages ++ fluxImages;
            inherit tokenFile;
          };

          environment.sessionVariables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
        };
    in
    {
      name = "k3s";
      globalTimeout = 1200;
      qemu.forceAccel = true;

      nodes.server =
        { pkgs, lib, ... }:
        let
          gitopsArtifact = self.lib.mkKubernetesGitops {
            inherit pkgs;
            extraModules = [
              podinfoModule
              testOverrides
            ];
          };

          ciliumChart = (inputs.nixhelm.charts { inherit pkgs; }).cilium.cilium;
          fluxOperatorChart =
            (inputs.nixhelm.charts { inherit pkgs; })."controlplaneio-fluxcd"."flux-operator";
          podinfoSrc = pkgs.fetchFromGitHub {
            owner = "stefanprodan";
            repo = "podinfo";
            rev = "6.11.0";
            hash = "sha256-BL/bk1Pzfr2tI776RV71xZjS6kVC3zZVbDtE4NkGakM=";
          };
          podinfoChart = "${podinfoSrc}/charts/podinfo";
        in
        {
          imports = [ common ];

          networking.hostName = "server";
          networking.firewall.allowedTCPPorts = [ 5000 ];

          services.k3s.role = "server";

          system.services.k3s-bootstrap-flux.configData."flux-instance.yaml".text = lib.mkForce (
            lib.generators.toYAML { } {
              apiVersion = "fluxcd.controlplane.io/v1";
              kind = "FluxInstance";
              metadata = {
                name = "flux";
                namespace = "flux-system";
              };
              spec = {
                distribution = {
                  version = "2.10.1";
                  registry = "ghcr.io/fluxcd";
                };
                sync = {
                  kind = "OCIRepository";
                  url = "oci://192.168.1.2:5000/flake-inator-cluster";
                  ref = "prod";
                  path = "clusters/prod";
                };
                kustomize.patches = fluxInstancePatches;
              };
            }
          );

          environment.etc."oci-registry/config.yml".text = ''
            version: 0.1
            log:
              level: error
            storage:
              filesystem:
                rootdirectory: /var/lib/registry
            http:
              addr: 0.0.0.0:5000
          '';

          systemd.services.oci-registry = {
            description = "Local test OCI registry";
            wantedBy = [ "multi-user.target" ];
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            preStart = "mkdir -p /var/lib/registry";
            serviceConfig = {
              ExecStart = "${pkgs.distribution}/bin/registry serve /etc/oci-registry/config.yml";
              Restart = "on-failure";
            };
          };

          systemd.services.seed-gitops = {
            description = "Seed local test OCI registry";
            wantedBy = [ "multi-user.target" ];
            after = [
              "k3s.service"
              "oci-registry.service"
            ];
            requires = [ "oci-registry.service" ];
            path = with pkgs; [
              kubernetes-helm
              fluxcd
              kubectl
              coreutils
              gnugrep
            ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            script = ''
              set -euo pipefail
              until kubectl get nodes >/dev/null 2>&1; do sleep 1; done
              kubectl create namespace flux-system --dry-run=client -o yaml | kubectl apply -f -
              mkdir -p /tmp/charts
              helm package ${ciliumChart} --destination /tmp/charts
              helm package ${fluxOperatorChart} --destination /tmp/charts
              helm package ${podinfoChart} --destination /tmp/charts
              helm push --plain-http /tmp/charts/cilium-*.tgz oci://192.168.1.2:5000/cilium/charts
              helm push --plain-http /tmp/charts/flux-operator-*.tgz oci://192.168.1.2:5000/controlplaneio-fluxcd/charts
              helm push --plain-http /tmp/charts/podinfo-*.tgz oci://192.168.1.2:5000/stefanprodan/charts
              rm -rf /tmp/gitops-artifact
              cp -rL ${gitopsArtifact} /tmp/gitops-artifact
              flux push artifact oci://192.168.1.2:5000/flake-inator-cluster:prod \
                --path=/tmp/gitops-artifact --source=flake-inator --revision=test \
                --insecure-registry
            '';
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              Restart = "on-failure";
              RestartSec = 5;
            };
          };

          systemd.services.k3s-bootstrap-flux.after = [ "seed-gitops.service" ];
          systemd.services.k3s-bootstrap-flux.requires = [ "seed-gitops.service" ];
        };

      nodes.agent =
        { nodes, ... }:
        {
          imports = [ common ];

          networking.hostName = "agent";

          services.k3s = {
            role = "agent";
            serverAddr = "https://${nodes.server.networking.primaryIPAddress}:6443";
          };
        };

      testScript = ''
        import datetime

        start_all()

        server.wait_for_unit("k3s.service", timeout=datetime.timedelta(seconds=180))
        server.wait_until_succeeds("kubectl get node server", timeout=datetime.timedelta(seconds=180))

        with subtest("cilium bootstrap unit"):
            server.wait_for_unit(
                "k3s-bootstrap-cilium.service",
                timeout=datetime.timedelta(seconds=360),
            )

        agent.wait_for_unit("k3s.service", timeout=datetime.timedelta(seconds=180))

        with subtest("agent joins cluster"):
            server.wait_until_succeeds("kubectl get node agent", timeout=datetime.timedelta(seconds=240))

        with subtest("all nodes Ready"):
            for node in ["server", "agent"]:
                server.wait_until_succeeds(
                    f"kubectl wait --for=condition=Ready node/{node} --timeout=180s",
                    timeout=datetime.timedelta(seconds=240),
                )

        with subtest("cilium runs on both nodes"):
            server.wait_until_succeeds(
                "kubectl -n kube-system rollout status ds/cilium --timeout=180s",
                timeout=datetime.timedelta(seconds=240),
            )
            server.wait_until_succeeds(
                "kubectl -n kube-system get pods -l k8s-app=cilium "
                "--field-selector spec.nodeName=agent --no-headers | grep -q Running",
                timeout=datetime.timedelta(seconds=240),
            )

        with subtest("flux operator bootstrap unit"):
            server.wait_for_unit(
                "k3s-bootstrap-flux.service",
                timeout=datetime.timedelta(seconds=420),
            )

        with subtest("flux reconciles infrastructure and apps"):
            server.wait_until_succeeds(
                "kubectl -n flux-system wait fluxinstance/flux --for=condition=Ready --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )
            server.wait_until_succeeds(
                "kubectl -n flux-system wait kustomization/infrastructure --for=condition=Ready --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )
            server.wait_until_succeeds(
                "kubectl -n flux-system wait kustomization/apps --for=condition=Ready --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )
            server.wait_until_succeeds(
                "kubectl -n flux-system wait helmrelease/cilium --for=condition=Ready --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )
            server.wait_until_succeeds(
                "kubectl -n flux-system wait helmrelease/flux-operator --for=condition=Ready --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )

        with subtest("podinfo runs on both nodes"):
            server.wait_until_succeeds(
                "kubectl -n podinfo wait deployment/podinfo --for=condition=Available --timeout=300s",
                timeout=datetime.timedelta(seconds=360),
            )
            for node in ["server", "agent"]:
                server.wait_until_succeeds(
                    f"kubectl -n podinfo get pods -l app.kubernetes.io/name=podinfo "
                    f"--field-selector spec.nodeName={node} --no-headers | grep -q Running",
                    timeout=datetime.timedelta(seconds=360),
                )

        with subtest("cilium bootstrap is idempotent"):
            cilium_secrets = server.succeed(
                "kubectl -n kube-system get secrets -l owner=helm,name=cilium -o name | wc -l"
            ).strip()
            server.succeed("systemctl restart k3s-bootstrap-cilium.service")
            t.assertEqual(
                server.succeed(
                    "kubectl -n kube-system get secrets -l owner=helm,name=cilium -o name | wc -l"
                ).strip(),
                cilium_secrets,
            )

        with subtest("flux bootstrap is idempotent"):
            flux_uid = server.succeed(
                "kubectl -n flux-system get fluxinstance flux -o jsonpath='{.metadata.uid}'"
            )
            flux_secrets = server.succeed(
                "kubectl -n flux-system get secrets -l owner=helm,name=flux-operator -o name | wc -l"
            ).strip()
            server.succeed("systemctl restart k3s-bootstrap-flux.service")
            t.assertEqual(
                server.succeed(
                    "kubectl -n flux-system get fluxinstance flux -o jsonpath='{.metadata.uid}'"
                ),
                flux_uid,
            )
            t.assertEqual(
                server.succeed(
                    "kubectl -n flux-system get secrets -l owner=helm,name=flux-operator -o name | wc -l"
                ).strip(),
                flux_secrets,
            )
      '';
    };
}
