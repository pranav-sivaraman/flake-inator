{ self, ... }:
{
  flake.nixidyModules.jellyfin =
    { charts, lib, ... }:
    let
      host = "jellyfin.praarthana.space";
      # Shared namespace for the media stack; holds the media-data PVC that
      # all *arr apps mount.
      namespace = "arrstack";
      dataClaim = "media-data";

      # TRaSH-recommended layout, shared with the *arr stack on one filesystem
      # (https://trash-guides.info/File-and-Folder-Structure/).
      dataDirs = [
        "torrents/books"
        "torrents/movies"
        "torrents/music"
        "torrents/tv"
        "usenet/incomplete"
        "usenet/complete/books"
        "usenet/complete/movies"
        "usenet/complete/music"
        "usenet/complete/tv"
        "media/books"
        "media/movies"
        "media/music"
        "media/tv"
      ];
    in
    {
      applications.jellyfin = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/jellyfin";

        resources = lib.mkMerge [
          (self.lib.mkHTTPRepository {
            chart = charts.jellyfin;
            inherit namespace;
          })
          {
            namespaces.${namespace}.metadata.labels = {
              "pod-security.kubernetes.io/enforce" = "restricted";
              "pod-security.kubernetes.io/audit" = "restricted";
              "pod-security.kubernetes.io/warn" = "restricted";
            };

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

            # One RWX dataset for downloads + library so hardlinks and atomic
            # moves work across apps. Grows in place via volume expansion.
            persistentVolumeClaims.${dataClaim}.spec = {
              storageClassName = "zfs-nfs";
              accessModes = [ "ReadWriteMany" ];
              resources.requests.storage = "500Gi";
            };

            helmReleases.jellyfin = self.lib.mkHelmRelease {
              chart = charts.jellyfin;
              inherit namespace;

              spec.values = {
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
                    image = "docker.io/library/busybox:1.37";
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
