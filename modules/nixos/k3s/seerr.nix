{ self, ... }:
{
  flake.nixidyModules.seerr =
    { charts, ... }:
    let
      inherit (self.lib) security;
      inherit (self.lib.arrstack) namespace;
      port = 5055;
      probe = {
        enabled = true;
        type = "HTTP";
        path = "/api/v1/settings/public";
        spec.timeoutSeconds = 3;
      };
    in
    {
      applications.seerr = {
        inherit namespace;
        output.path = "apps/seerr";

        resources = {
          persistentVolumeClaims.seerr-config.spec = {
            storageClassName = "openebs-zfspv";
            accessModes = [ "ReadWriteOnce" ];
            resources.requests.storage = "5Gi";
          };

          helmReleases.seerr = self.lib.mkHelmRelease {
            chart = charts.app-template;
            inherit namespace;

            spec.values = {
              defaultPodOptions = {
                automountServiceAccountToken = false;
                securityContext = security.pod;
              };

              controllers.seerr = {
                strategy = "Recreate";
                containers.seerr = {
                  image = {
                    repository = "ghcr.io/seerr-team/seerr";
                    tag = "v3.5.2";
                  };
                  securityContext = security.container;
                  probes = {
                    startup = {
                      enabled = true;
                      spec.failureThreshold = 30;
                    };
                    readiness = probe;
                    liveness = probe;
                  };
                };
              };

              service.seerr = {
                controller = "seerr";
                ports.http = { inherit port; };
              };

              persistence.config = {
                existingClaim = "seerr-config";
                globalMounts = [ { path = "/app/config"; } ];
              };
            };
          };

          httpRoutes.seerr.spec = {
            hostnames = [ "seerr.praarthana.space" ];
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
                  {
                    name = "seerr";
                    inherit port;
                  }
                ];
              }
            ];
          };
        };
      };
    };
}
