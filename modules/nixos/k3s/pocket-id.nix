{ ... }:
{
  flake.nixidyModules.pocket-id =
    { ... }:
    let
      host = "pocket-id.praarthana.space";
    in
    {
      applications.pocket-id = {
        namespace = "pocket-id";
        createNamespace = true;
        output.path = "apps/pocket-id";

        objects = [
          {
            apiVersion = "postgresql.cnpg.io/v1";
            kind = "Cluster";
            metadata = {
              name = "pocket-id-db";
              namespace = "pocket-id";
            };
            spec = {
              instances = 1;
              storage = {
                size = "5Gi";
                storageClass = "openebs-zfspv";
              };
            };
          }
        ];

        resources = {
          ociRepositories.pocket-id.spec = {
            interval = "1h";
            url = "oci://ghcr.io/pocket-id/charts/pocket-id";
            ref.tag = "3.5.0";
          };

          helmReleases.pocket-id.spec = {
            releaseName = "pocket-id";
            targetNamespace = "pocket-id";
            storageNamespace = "pocket-id";
            interval = "1h";
            chartRef = {
              kind = "OCIRepository";
              name = "pocket-id";
            };
            values = {
              appUrl = "https://${host}";
              existingSecret = "pocket-id";
              # Keep the chart created but stopped until the v3 export is restored.
              replicaCount = 0;
              extraEnv = [
                {
                  name = "DB_CONNECTION_STRING";
                  valueFrom.secretKeyRef = {
                    name = "pocket-id-db-app";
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
