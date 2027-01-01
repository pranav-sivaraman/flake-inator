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
          configMaps.renovate-app-token.data."github-app-token.mjs" = ''
            import { createSign } from "node:crypto";
            import { readFileSync, writeFileSync } from "node:fs";

            const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
            const now = Math.floor(Date.now() / 1000);
            const unsigned =
              encode({ alg: "RS256", typ: "JWT" }) +
              "." +
              encode({ iat: now - 60, exp: now + 540, iss: process.env.APP_ID });
            const signer = createSign("RSA-SHA256");
            signer.update(unsigned);
            const jwt =
              unsigned +
              "." +
              signer.sign(
                readFileSync("/var/run/secrets/github-app/private-key.pem"),
                "base64url",
              );

            const response = await fetch(
              "https://api.github.com/app/installations/" +
                process.env.INSTALLATION_ID +
                "/access_tokens",
              {
                method: "POST",
                headers: {
                  Accept: "application/vnd.github+json",
                  Authorization: "Bearer " + jwt,
                  "Content-Type": "application/json",
                  "User-Agent": "flake-inator-renovate",
                  "X-GitHub-Api-Version": "2022-11-28",
                },
                body: "{}",
              },
            );
            if (!response.ok) {
              throw new Error(
                "GitHub App token request failed with HTTP " + response.status,
              );
            }
            const { token } = await response.json();
            if (!token?.startsWith("ghs_")) {
              throw new Error("GitHub App token response did not contain an installation token");
            }
            writeFileSync("/token/github-token", token, { mode: 0o600 });
          '';

          persistentVolumeClaims.renovate-cache.spec = {
            storageClassName = "openebs-zfspv-scribble";
            accessModes = [ "ReadWriteOnce" ];
            resources.requests.storage = "5Gi";
          };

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
                initContainers = [
                  {
                    name = "github-app-token";
                    image = self.lib.imageRef "renovate";
                    securityContext = security.container;
                    command = [
                      "/bin/node"
                      "/scripts/github-app-token.mjs"
                    ];
                    env = [
                      {
                        name = "APP_ID";
                        valueFrom.secretKeyRef = {
                          name = "renovate-secrets";
                          key = "app-id";
                        };
                      }
                      {
                        name = "INSTALLATION_ID";
                        valueFrom.secretKeyRef = {
                          name = "renovate-secrets";
                          key = "installation-id";
                        };
                      }
                    ];
                    volumeMounts = [
                      {
                        name = "app-script";
                        mountPath = "/scripts";
                        readOnly = true;
                      }
                      {
                        name = "app-credentials";
                        mountPath = "/var/run/secrets/github-app";
                        readOnly = true;
                      }
                      {
                        name = "token";
                        mountPath = "/token";
                      }
                    ];
                  }
                ];
                containers = [
                  {
                    name = "renovate";
                    image = self.lib.imageRef "renovate";
                    securityContext = security.container;
                    command = [
                      "/bin/bash"
                      "-c"
                    ];
                    args = [
                      ''
                        export RENOVATE_TOKEN="$(</var/run/secrets/renovate/github-token)"
                        exec /usr/local/sbin/renovate-entrypoint.sh \
                          --platform=github \
                          --autodiscover=false \
                          pranav-sivaraman/flake-inator
                      ''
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
                      {
                        name = "token";
                        mountPath = "/var/run/secrets/renovate";
                        readOnly = true;
                      }
                    ];
                  }
                ];
                volumes = [
                  {
                    name = "work";
                    persistentVolumeClaim.claimName = "renovate-cache";
                  }
                  {
                    name = "token";
                    emptyDir.medium = "Memory";
                  }
                  {
                    name = "app-script";
                    configMap.name = "renovate-app-token";
                  }
                  {
                    name = "app-credentials";
                    secret = {
                      secretName = "renovate-secrets";
                      defaultMode = 288;
                      items = [
                        {
                          key = "private-key.pem";
                          path = "private-key.pem";
                        }
                      ];
                    };
                  }
                ];
              };
            };
          };
        };
      };

      applications.secrets.extraRawYamls = [
        "${self}/secrets/cluster-renovate.yaml"
      ];
    };
}
