{ self, ... }:
{
  flake.nixidyModules.immich =
    { charts, ... }:
    let
      host = "photos.praarthana.space";
      namespace = "immich";
    in
    {
      applications.immich = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/immich";

        resources = {
          namespaces.${namespace}.metadata.labels = {
            "pod-security.kubernetes.io/enforce" = "restricted";
            "pod-security.kubernetes.io/audit" = "restricted";
            "pod-security.kubernetes.io/warn" = "restricted";
          };

          cnpgClusters.immich-db.spec = {
            instances = 1;
            enableSuperuserAccess = true;
            storage = {
              size = "10Gi";
              storageClass = "openebs-zfspv";
            };
            imageName = self.lib.imageRef "postgresql-standard";
            postgresql = {
              shared_preload_libraries = [ "vchord.so" ];
              extensions = [
                {
                  name = "vchord";
                  image.reference = "ghcr.io/pgsty/cnpg/vchord:1.5.0-19";
                }
              ];
            };
          };

          cnpgDatabases.immich-db.spec = {
            name = "app";
            owner = "app";
            cluster.name = "immich-db";
            extensions = [
              {
                name = "vector";
                ensure = "present";
              }
              {
                name = "vchord";
                ensure = "present";
              }
              {
                name = "earthdistance";
                ensure = "present";
              }
              {
                name = "cube";
                ensure = "present";
              }
            ];
          };

          cnpgDatabaseRoles.immich.spec = {
            cluster.name = "immich-db";
            name = "immich";
            login = false;
            superuser = false;
          };

          persistentVolumeClaims.immich-library = {
            metadata.annotations = {
              "k8up.io/backup" = "true";
              "k8up.io/backup-restic-args" = builtins.toJSON [
                "--exclude=/data/immich-library/thumbs"
                "--exclude=/data/immich-library/encoded-video"
              ];
            };
            spec = {
              storageClassName = "zfs-nfs";
              accessModes = [ "ReadWriteMany" ];
              resources.requests.storage = "500Gi";
            };
          };

          k8upPodConfigs.immich.spec.template.spec = {
            securityContext = self.lib.security.pod;
            containers = [
              {
                name = "k8up";
                securityContext = self.lib.security.container;
              }
            ];
          };

          k8upSchedules.immich.spec = {
            # Immich writes its daily database dump to the library PVC at 02:00 UTC.
            backup.schedule = "0 3 * * *";
            podConfigRef.name = "immich";
            backend = {
              repoPasswordSecretRef = {
                name = "k8up-b2";
                key = "restic-password";
              };
              s3 = {
                endpoint = "https://s3.us-east-005.backblazeb2.com";
                bucket = "flake-inator/immich";
                accessKeyIDSecretRef = {
                  name = "k8up-b2";
                  key = "access-key-id";
                };
                secretAccessKeySecretRef = {
                  name = "k8up-b2";
                  key = "secret-access-key";
                };
              };
            };
          };

          helmReleases.immich = self.lib.mkHelmRelease {
            chart = charts.immich;
            inherit namespace;

            spec.values = {
              defaultPodOptions.securityContext = self.lib.security.pod;

              controllers.main = {
                replicas = 1;
                containers.main.securityContext = self.lib.security.container;
                containers.main.env = {
                  DB_HOSTNAME = "immich-db-rw";
                  DB_DATABASE_NAME = "app";
                  DB_USERNAME.valueFrom.secretKeyRef = {
                    name = "immich-db-superuser";
                    key = "username";
                  };
                  DB_PASSWORD.valueFrom.secretKeyRef = {
                    name = "immich-db-superuser";
                    key = "password";
                  };
                };
              };

              immich.persistence.library.existingClaim = "immich-library";
              server.controllers.main.containers.main.image = self.lib.image "immich-server";
              machine-learning.controllers.main.containers.main.image = self.lib.image "immich-machine-learning";
              valkey = {
                enabled = true;
                controllers.main.containers.main.image = self.lib.image "valkey";
              };
            };
          };

          httpRoutes.immich.spec = {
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
                    name = "immich-server";
                    port = 2283;
                  }
                ];
              }
            ];
          };
        };
      };

      applications.secrets.extraRawYamls = [
        "${self}/secrets/cluster-immich.yaml"
      ];
    };
}
