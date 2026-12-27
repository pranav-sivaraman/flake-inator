{ ... }:
{
  flake.nixidyModules.pocket-id =
    { ... }:
    let
      host = "pocket-id.praarthana.space";
      labels.app = "pocket-id";
    in
    {
      applications.pocket-id = {
        namespace = "pocket-id";
        createNamespace = true;
        output.path = "apps/pocket-id";

        resources = {
          persistentVolumeClaims.data.spec = {
            storageClassName = "openebs-zfspv";
            accessModes = [ "ReadWriteOnce" ];
            resources.requests.storage = "5Gi";
          };

          deployments.pocket-id.spec = {
            # Restore /app/data and supply the original encryption key before scaling to 1.
            replicas = 0;
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata.labels = labels;
              spec = {
                automountServiceAccountToken = false;
                volumes.data.persistentVolumeClaim.claimName = "data";
                containers.pocket-id = {
                  image = "ghcr.io/pocket-id/pocket-id:v2.19.3";
                  ports.http.containerPort = 1411;
                  volumeMounts."/app/data".name = "data";
                  env = {
                    APP_URL.value = "https://${host}";
                    TRUST_PROXY.value = "true";
                    ENCRYPTION_KEY.valueFrom.secretKeyRef = {
                      name = "pocket-id";
                      key = "ENCRYPTION_KEY";
                    };
                  };
                };
              };
            };
          };

          services.pocket-id.spec = {
            selector = labels;
            ports.http.port = 1411;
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
