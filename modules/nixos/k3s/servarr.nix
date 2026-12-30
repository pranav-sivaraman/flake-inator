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
          image ? name,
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
                    image = import "${self}/images/${image}";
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

      # HD and UHD share the pinned image and /data, but not their config PVCs.
      mkMediaPair =
        image: port:
        lib.genAttrs [ image "${image}-uhd" ] (
          name:
          mkServarr name {
            inherit image port;
            media = true;
          }
        );
    in
    {
      applications =
        mkMediaPair "sonarr" 8989
        // mkMediaPair "radarr" 7878
        // {
          prowlarr = mkServarr "prowlarr" {
            port = 9696;
            storage = "2Gi";
          };
        };
    };
}
