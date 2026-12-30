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

          persistentVolumeClaims.immich-library.spec = {
            storageClassName = "zfs-nfs";
            accessModes = [ "ReadWriteMany" ];
            resources.requests.storage = "500Gi";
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
              server.controllers.main.containers.main.image = import "${self}/images/immich-server";
              machine-learning.controllers.main.containers.main.image =
                import "${self}/images/immich-machine-learning";
              valkey = {
                enabled = true;
                controllers.main.containers.main.image = import "${self}/images/valkey";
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
    };
}
