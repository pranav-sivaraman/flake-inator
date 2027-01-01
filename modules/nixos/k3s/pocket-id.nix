{ self, ... }:
{
  flake.nixidyModules.pocket-id =
    { charts, ... }:
    let
      host = "pocket-id.praarthana.space";
      namespace = "pocket-id";
      dbClusterName = "pocket-id-db";
    in
    {
      applications.pocket-id = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/pocket-id";

        resources = {
          namespaces.${namespace}.metadata.labels = {
            "pod-security.kubernetes.io/enforce" = "restricted";
            "pod-security.kubernetes.io/audit" = "restricted";
            "pod-security.kubernetes.io/warn" = "restricted";
          };

          cnpgClusters.${dbClusterName}.spec = {
            instances = 1;
            imageName = self.lib.imageRef "postgresql-system";
            storage = {
              size = "5Gi";
              storageClass = "openebs-zfspv";
            };
          };

          k8upPodConfigs.pocket-id.spec.template.spec = {
            securityContext = self.lib.security.pod;
            containers = [
              {
                name = "k8up";
                securityContext = self.lib.security.container;
              }
            ];
          };

          k8upSchedules.pocket-id.spec = {
            backup.schedule = "30 3 * * *";
            podConfigRef.name = "pocket-id";
            backend = {
              repoPasswordSecretRef = {
                name = "k8up-b2";
                key = "restic-password";
              };
              s3 = {
                endpoint = "https://s3.us-east-005.backblazeb2.com";
                bucket = "flake-inator/pocket-id";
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

          helmReleases.pocket-id = self.lib.mkHelmRelease {
            chart = charts.pocket-id;
            inherit namespace;

            spec.values = {
              image = self.lib.imageWithDigestTag "pocket-id";
              appUrl = "https://${host}";
              existingSecret = "pocket-id-secrets";
              replicaCount = 1;
              podAnnotations = {
                "k8up.io/backupcommand" = "/app/pocket-id export --path -";
                "k8up.io/file-extension" = ".zip";
              };
              extraEnv = [
                {
                  name = "DB_CONNECTION_STRING";
                  valueFrom.secretKeyRef = {
                    # CloudNativePG creates this Secret for the application user.
                    name = "${dbClusterName}-app";
                    key = "uri";
                  };
                }
              ];
            };
          };

          httpRoutes.pocket-id.spec = {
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
                    name = "pocket-id";
                    port = 1411;
                  }
                ];
              }
            ];
          };
        };
      };

      applications.secrets.extraRawYamls = [
        "${self}/secrets/cluster-pocket-id.yaml"
      ];
    };
}
