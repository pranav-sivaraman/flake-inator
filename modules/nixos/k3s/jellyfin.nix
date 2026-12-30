{ self, ... }:
{
  flake.nixidyModules.jellyfin =
    { charts, lib, ... }:
    let
      host = "jellyfin.praarthana.space";
      inherit (self.lib.arrstack) namespace dataClaim dataDirs;
    in
    {
      applications.jellyfin = {
        inherit namespace;
        output.path = "apps/jellyfin";

        resources = lib.mkMerge [
          (self.lib.mkHTTPRepository {
            chart = charts.jellyfin;
            inherit namespace;
          })
          {
            persistentVolumeClaims.jellyfin-config.spec = {
              storageClassName = "openebs-zfspv";
              accessModes = [ "ReadWriteOnce" ];
              resources.requests.storage = "10Gi";
            };

            persistentVolumeClaims.jellyfin-cache.spec = {
              storageClassName = "openebs-zfspv-scribble";
              accessModes = [ "ReadWriteOnce" ];
              resources.requests.storage = "10Gi";
            };

            helmReleases.jellyfin = self.lib.mkHelmRelease {
              chart = charts.jellyfin;
              inherit namespace;

              spec.values = {
                image = self.lib.imageWithDigestTag "jellyfin";
                podSecurityContext = self.lib.security.pod;
                securityContext = self.lib.security.container;

                jellyfin.env = [
                  {
                    name = "JELLYFIN_PublishedServerUrl";
                    value = "https://${host}";
                  }
                ];

                persistence = {
                  config.existingClaim = "jellyfin-config";
                  # The shared media tree comes from the dataClaim PVC below;
                  # the chart's /media volume stays unused (emptyDir).
                  media.enabled = false;
                  cache = {
                    enabled = true;
                    existingClaim = "jellyfin-cache";
                  };
                };

                volumes = [
                  {
                    name = "data";
                    persistentVolumeClaim.claimName = dataClaim;
                  }
                ];

                # Jellyfin only sees the media subtree, read-only.
                volumeMounts = [
                  {
                    name = "data";
                    mountPath = "/data/media";
                    subPath = "media";
                    readOnly = true;
                  }
                ];

                # Create the folder skeleton before the main container mounts
                # the `media` subPath (subPath must already exist).
                extraInitContainers = [
                  {
                    name = "init-data-dirs";
                    image = self.lib.imageRef "busybox";
                    securityContext = self.lib.security.container;
                    command = [
                      "sh"
                      "-c"
                      ("mkdir -p " + lib.concatMapStringsSep " " (dir: "/data/${dir}") dataDirs)
                    ];
                    volumeMounts = [
                      {
                        name = "data";
                        mountPath = "/data";
                      }
                    ];
                  }
                ];
              };
            };

            httpRoutes.jellyfin.spec = {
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
                      name = "jellyfin";
                      port = 8096;
                    }
                  ];
                }
              ];
            };
          }
        ];
      };
    };
}
