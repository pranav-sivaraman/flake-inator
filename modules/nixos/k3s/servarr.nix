{ self, ... }:
{
  flake.nixidyModules.servarr =
    { charts, lib, ... }:
    let
      inherit (self.lib) security;
      inherit (self.lib.arrstack) namespace dataClaim;

      mkServarr =
        name:
        {
          port,
          tag,
          storage ? "5Gi",
          media ? false,
        }:
        let
          configClaim = "${name}-config";
        in
        {
          inherit namespace;
          output.path = "apps/${name}";

          resources = {
            # Keep each application's SQLite database on local ZFS, not NFS.
            persistentVolumeClaims.${configClaim}.spec = {
              storageClassName = "openebs-zfspv";
              accessModes = [ "ReadWriteOnce" ];
              resources.requests.storage = storage;
            };

            helmReleases.${name} = self.lib.mkHelmRelease {
              chart = charts.app-template;
              inherit namespace;

              spec.values = {
                defaultPodOptions = {
                  automountServiceAccountToken = false;
                  securityContext = security.pod;
                };

                controllers.${name} = {
                  strategy = "Recreate";
                  containers.${name} = {
                    # TODO: Consider building these images from Nixpkgs instead.
                    image = {
                      repository = "ghcr.io/home-operations/${name}";
                      inherit tag;
                    };
                    securityContext = security.container;
                    probes = {
                      startup = {
                        enabled = true;
                        spec.failureThreshold = 30;
                      };
                      readiness.enabled = true;
                      liveness.enabled = true;
                    };
                  };
                };

                service.${name} = {
                  controller = name;
                  ports.http = { inherit port; };
                };

                persistence = {
                  config.existingClaim = configClaim;
                }
                // lib.optionalAttrs media {
                  # A single /data mount keeps downloads and the library on one filesystem.
                  data.existingClaim = dataClaim;
                };
              };
            };

            httpRoutes.${name}.spec = {
              hostnames = [ "${name}.praarthana.space" ];
              parentRefs = [
                {
                  name = "shared";
                  namespace = "gateway";
                  sectionName = "https";
                }
              ];
              rules = [
                {
                  backendRefs = [
                    { inherit name port; }
                  ];
                }
              ];
            };
          };
        };
    in
    {
      applications = lib.mapAttrs mkServarr {
        sonarr = {
          port = 8989;
          tag = "4.0.20.3012";
          media = true;
        };
        radarr = {
          port = 7878;
          tag = "7.1.2.11103";
          media = true;
        };
        prowlarr = {
          port = 9696;
          tag = "3.2.1.5871";
          storage = "2Gi";
        };
      };
    };
}
