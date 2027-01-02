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
      "torrents/movies-uhd"
      "torrents/music"
      "torrents/tv"
      "torrents/tv-uhd"
      "usenet/incomplete"
      "usenet/complete/books"
      "usenet/complete/movies"
      "usenet/complete/movies-uhd"
      "usenet/complete/music"
      "usenet/complete/tv"
      "usenet/complete/tv-uhd"
      "media/books"
      "media/movies"
      "media/movies-uhd"
      "media/music"
      "media/tv"
      "media/tv-uhd"
    ];
  };

  flake.nixidyModules.arrstack =
    _:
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
          # TODO: Revisit zrepl retention for media-data. Snapshots keep deleted
          # downloads and media outside the PVC's refquota. Consider a separate
          # non-snapshotted NFS storage class rather than hardcoding a PVC UUID.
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

      applications.secrets.extraRawYamls = [
        "${self}/secrets/cluster-arrstack.yaml"
      ];
    };
}
