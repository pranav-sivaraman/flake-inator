{ self, ... }:
{
  flake.nixidyModules.renovate =
    _:
    let
      inherit (self.lib) security;
    in
    {
      applications.renovate = {
        namespace = "renovate";
        createNamespace = true;
        output.path = "apps/renovate";

        resources = {
          namespaces.renovate.metadata.labels = {
            "pod-security.kubernetes.io/enforce" = "restricted";
            "pod-security.kubernetes.io/audit" = "restricted";
            "pod-security.kubernetes.io/warn" = "restricted";
          };

          cronJobs.renovate.spec = {
            schedule = "0 * * * *";
            timeZone = "Etc/UTC";
            concurrencyPolicy = "Forbid";
            jobTemplate.spec = {
              backoffLimit = 1;
              activeDeadlineSeconds = 2700;
              template.spec = {
                automountServiceAccountToken = false;
                restartPolicy = "Never";
                # Use the Renovate image's non-root user for its tool cache.
                securityContext = security.pod // {
                  runAsUser = 12021;
                  runAsGroup = 12021;
                  fsGroup = 12021;
                };
                containers = [
                  {
                    name = "renovate";
                    image = self.lib.imageRef "renovate";
                    securityContext = security.container;
                    args = [
                      "--platform=github"
                      "--autodiscover=false"
                      "--dry-run=full" # Remove after checking the first run's logs.
                      "pranav-sivaraman/flake-inator"
                    ];
                    env = [
                      {
                        name = "RENOVATE_TOKEN";
                        # Manually provision a fine-grained PAT scoped to this repository.
                        valueFrom.secretKeyRef = {
                          name = "renovate-github";
                          key = "token";
                        };
                      }
                    ];
                    resources = {
                      requests.cpu = "250m";
                      requests.memory = "512Mi";
                      limits.memory = "2Gi";
                    };
                    volumeMounts = [
                      {
                        name = "work";
                        mountPath = "/tmp/renovate";
                      }
                    ];
                  }
                ];
                volumes = [
                  {
                    name = "work";
                    emptyDir = { };
                  }
                ];
              };
            };
          };
        };
      };
    };
}
