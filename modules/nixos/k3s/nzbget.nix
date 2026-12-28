{ self, ... }:
{
  flake.nixidyModules.nzbget =
    { charts, ... }:
    let
      host = "nzbget.praarthana.space";
      port = 6789;
      inherit (self.lib) security;
      inherit (self.lib.arrstack) namespace dataClaim;
    in
    {
      applications.nzbget = {
        inherit namespace;
        output.path = "apps/nzbget";

        resources = {
          persistentVolumeClaims.nzbget-config.spec = {
            storageClassName = "openebs-zfspv";
            accessModes = [ "ReadWriteOnce" ];
            resources.requests.storage = "5Gi";
          };

          helmReleases.nzbget = self.lib.mkHelmRelease {
            chart = charts.app-template;
            inherit namespace;

            spec.values = {
              defaultPodOptions = {
                automountServiceAccountToken = false;
                securityContext = security.pod;
              };

              secrets.nzbget.stringData = {
                username = "nzbget";
                password = {
                  value = "{{ randAlphaNum 32 }}";
                  preferExistingSecret = true;
                };
              };

              controllers.nzbget = {
                strategy = "Recreate";
                containers.nzbget = {
                  image = {
                    repository = "ghcr.io/nzbgetcom/nzbget";
                    tag = "v26.3";
                  };
                  securityContext = security.container;
                  env = {
                    # Match the image account so the non-root entrypoint skips usermod/groupmod.
                    PUID = toString security.pod.runAsUser;
                    PGID = toString security.alpineUsersGid;
                    NZBGET_USER.valueFrom.secretKeyRef = {
                      name = "nzbget";
                      key = "username";
                    };
                    NZBGET_PASS.valueFrom.secretKeyRef = {
                      name = "nzbget";
                      key = "password";
                    };
                  };
                  probes = {
                    readiness.enabled = true;
                    liveness.enabled = true;
                  };
                };
              };

              service.nzbget = {
                controller = "nzbget";
                ports.http = { inherit port; };
              };

              # Before downloading, set these paths in the NZBGet UI. The image's
              # default /downloads directory is not on a persistent volume.
              # MainDir = /config
              # DestDir = /data/usenet/complete
              # InterDir = /data/usenet/incomplete
              persistence = {
                config.existingClaim = "nzbget-config";
                data = {
                  existingClaim = dataClaim;
                  globalMounts = [
                    {
                      path = "/data/usenet";
                      subPath = "usenet";
                    }
                  ];
                };
              };
            };
          };

          httpRoutes.nzbget.spec = {
            hostnames = [ host ];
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
                    name = "nzbget";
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
