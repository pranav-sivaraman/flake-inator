{ self, ... }:
{
  flake.lib.arrstack = {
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
  };

  flake.nixidyModules.arrstack =
    { ... }:
    let
      inherit (self.lib.arrstack) namespace dataClaim;

      # Removing an app should never prune the shared namespace or media library.
      preventPrune = {
        "kustomize.toolkit.fluxcd.io/prune" = "disabled";
      };
    in
    {
      applications.arrstack = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/arrstack";

        resources = {
          namespaces.${namespace}.metadata = {
            annotations = preventPrune;
            labels = {
              "pod-security.kubernetes.io/enforce" = "restricted";
              "pod-security.kubernetes.io/audit" = "restricted";
              "pod-security.kubernetes.io/warn" = "restricted";
            };
          };

          # One RWX dataset for downloads + library so hardlinks and atomic
          # moves work across apps. Grows in place via volume expansion.
          persistentVolumeClaims.${dataClaim} = {
            metadata.annotations = preventPrune;
            spec = {
              storageClassName = "zfs-nfs";
              accessModes = [ "ReadWriteMany" ];
              resources.requests.storage = "500Gi";
            };
          };
        };
      };
    };
}
