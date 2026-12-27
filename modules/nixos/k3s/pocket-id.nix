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
            replicas = 1;
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata.labels = labels;
              spec = {
                automountServiceAccountToken = false;
                volumes = {
                  data.persistentVolumeClaim.claimName = "data";
                  cache.emptyDir = { };
                  tmp.emptyDir = { };
                };
                initContainers.prepare = {
                  image = "busybox:1.37.0";
                  command = [
                    "sh"
                    "-c"
                    "chown -R 65532:65532 /app/data /app/cache /tmp"
                  ];
                  volumeMounts = {
                    "/app/data".name = "data";
                    "/app/cache".name = "cache";
                    "/tmp".name = "tmp";
                  };
                  securityContext = {
                    runAsUser = 0;
                    runAsGroup = 0;
                    allowPrivilegeEscalation = false;
                  };
                };
                containers.pocket-id = {
                  image = "ghcr.io/pocket-id/pocket-id:v3.5.0";
                  ports.http.containerPort = 1411;
                  securityContext = {
                    runAsNonRoot = true;
                    runAsUser = 65532;
                    runAsGroup = 65532;
                    allowPrivilegeEscalation = false;
                  };
                  volumeMounts = {
                    "/app/data".name = "data";
                    "/app/cache".name = "cache";
                    "/tmp".name = "tmp";
                  };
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
