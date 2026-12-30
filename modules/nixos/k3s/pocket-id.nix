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

          helmReleases.pocket-id = self.lib.mkHelmRelease {
            chart = charts.pocket-id;
            inherit namespace;

            spec.values = {
              image = self.lib.imageWithDigestTag "pocket-id";
              appUrl = "https://${host}";
              existingSecret = "pocket-id";
              replicaCount = 1;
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
    };
}
