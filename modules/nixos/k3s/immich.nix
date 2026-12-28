_:
{
  flake.nixidyModules.immich =
    _:
    let
      host = "photos.praarthana.space";
      namespace = "immich";
      release = "immich";
    in
    {
      applications.immich = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/immich";

        objects = [
          {
            apiVersion = "postgresql.cnpg.io/v1";
            kind = "Cluster";
            metadata = {
              name = "immich-db";
              inherit namespace;
            };
            spec = {
              instances = 1;
              enableSuperuserAccess = true;
              storage = {
                size = "10Gi";
                storageClass = "openebs-zfspv";
              };
              imageName = "ghcr.io/cloudnative-pg/postgresql:19.0-standard-trixie";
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
          }
          {
            apiVersion = "postgresql.cnpg.io/v1";
            kind = "Database";
            metadata = {
              name = "immich-db";
              inherit namespace;
            };
            spec = {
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
          }
          {
            apiVersion = "postgresql.cnpg.io/v1";
            kind = "DatabaseRole";
            metadata = {
              name = "immich";
              inherit namespace;
            };
            spec = {
              cluster.name = "immich-db";
              name = "immich";
              login = false;
              superuser = false;
            };
          }
        ];

        resources = {
          persistentVolumeClaims.immich-library.spec = {
            storageClassName = "zfs-nfs";
            accessModes = [ "ReadWriteMany" ];
            resources.requests.storage = "500Gi";
          };

          ociRepositories.immich.spec = {
            interval = "1h";
            url = "oci://ghcr.io/immich-app/immich-charts/immich";
            ref.tag = "0.14.0";
          };

          helmReleases.immich.spec = {
            releaseName = release;
            targetNamespace = namespace;
            storageNamespace = namespace;
            interval = "1h";
            chartRef = {
              kind = "OCIRepository";
              name = "immich";
            };

            values = {
              controllers.main = {
                replicas = 1;
                containers.main.image.tag = "v4.0.1";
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
              valkey.enabled = true;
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
