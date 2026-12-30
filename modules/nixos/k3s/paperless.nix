{ self, ... }:
{
  flake.nixidyModules.paperless =
    { charts, lib, ... }:
    let
      inherit (self.lib) security;
      namespace = "paperless";
      host = "pdfs.praarthana.space";
      dbClusterName = "paperless-db";
      port = 8000;
      webdavPort = 6065;
      webdavProbe = {
        enabled = true;
        type = "HTTP";
        path = "/__webdav__/health";
      };
      httpsRoute = hostname: name: port: {
        hostnames = [ hostname ];
        parentRefs = [
          {
            name = "shared";
            namespace = "gateway";
            sectionName = "https";
          }
        ];
        rules = [ { backendRefs = [ { inherit name port; } ]; } ];
      };

      claim = storageClassName: accessMode: size: {
        spec = {
          inherit storageClassName;
          accessModes = [ accessMode ];
          resources.requests.storage = size;
        };
      };
      nfs = claim "zfs-nfs" "ReadWriteMany";
      paperlessMount = dir: {
        existingClaim = "paperless-${dir}";
        advancedMounts.paperless.paperless = [ { path = "/usr/src/paperless/${dir}"; } ];
      };
      secretRef = name: key: {
        valueFrom.secretKeyRef = { inherit name key; };
      };
      probes = {
        startup = {
          enabled = true;
          spec.failureThreshold = 30;
        };
        readiness.enabled = true;
        liveness.enabled = true;
      };
    in
    {
      applications.paperless = {
        inherit namespace;
        createNamespace = true;
        output.path = "apps/paperless";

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
              size = "10Gi";
              storageClass = "openebs-zfspv";
            };
          };

          persistentVolumeClaims = {
            paperless-media = nfs "100Gi";
            paperless-consume = nfs "10Gi";
            paperless-export = nfs "110Gi";
            paperless-data = claim "openebs-zfspv" "ReadWriteOnce" "5Gi";
            paperless-valkey = claim "openebs-zfspv-scribble" "ReadWriteOnce" "1Gi";
          };

          # Only the Paperless pod needs access to the broker and converters.
          networkPolicies.paperless-backends.spec = {
            podSelector.matchExpressions = [
              {
                key = "app.kubernetes.io/controller";
                operator = "In";
                values = [
                  "valkey"
                  "tika"
                  "gotenberg"
                ];
              }
            ];
            policyTypes = [ "Ingress" ];
            ingress = [
              {
                from = [ { podSelector.matchLabels."app.kubernetes.io/controller" = "paperless"; } ];
              }
            ];
          };

          k8upPodConfigs.paperless.spec.template.spec = {
            securityContext = security.pod;
            containers = [
              {
                name = "k8up";
                securityContext = security.container;
              }
            ];
          };

          k8upSchedules.paperless.spec = {
            backup.schedule = "0 4 * * *"; # 04:00 UTC
            podConfigRef.name = "paperless";
            backend = {
              repoPasswordSecretRef = {
                name = "k8up-b2";
                key = "restic-password";
              };
              s3 = {
                endpoint = "https://s3.us-east-005.backblazeb2.com";
                bucket = "flake-inator/paperless";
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

          helmReleases.paperless = self.lib.mkHelmRelease {
            chart = charts.app-template;
            inherit namespace;

            spec.values = {
              defaultPodOptions = {
                automountServiceAccountToken = false;
                securityContext = security.pod;
              };

              # Generate on first install, not in the Nix store or GitOps artifact.
              secrets.paperless.stringData = {
                secret-key = {
                  value = "{{ randAlphaNum 64 }}";
                  preferExistingSecret = true;
                };
                admin-password = {
                  value = "{{ randAlphaNum 32 }}";
                  preferExistingSecret = true;
                };
              };

              # The ES-580W creates an empty file, locks it, then overwrites it with the PDF.
              # Grant create/read/update on the inbox only, never delete.
              configMaps.webdav = {
                includeChecksumInControllers = [ "webdav" ];
                data."config.yml" = ''
                  port: ${toString webdavPort}
                  directory: /data
                  listing:
                    enabled: true
                  users:
                    - username: scanner
                      password: "{env}SCANNER_PASSWORD_HASH"
                      permissions: CRU
                '';
              };

              controllers = {
                webdav = {
                  # WebDAV locks are in memory; don't overlap replicas during upgrades.
                  strategy = "Recreate";
                  containers.webdav = {
                    image = import "${self}/images/webdav";
                    securityContext = security.container // {
                      readOnlyRootFilesystem = true;
                    };
                    env.SCANNER_PASSWORD_HASH = secretRef "paperless-webdav" "password-hash";
                    probes = {
                      readiness = webdavProbe;
                      liveness = webdavProbe;
                    };
                    resources = {
                      requests = {
                        cpu = "10m";
                        memory = "32Mi";
                      };
                      limits.memory = "128Mi";
                    };
                  };
                };

                paperless = {
                  strategy = "Recreate";
                  pod.annotations = {
                    # Keep --delete scoped to the incremental backup, not manual exports.
                    # K8up captures stdout, so only emit tar data after a successful export.
                    "k8up.io/backupcommand" = lib.trim ''
                      flock -n /tmp/paperless-k8up.lock sh -ec '
                        umask 077
                        dir=/usr/src/paperless/export/k8up
                        mkdir -p "$dir"
                        document_exporter "$dir" --delete --no-progress-bar >&2
                        test -s "$dir/manifest.json"
                        exec tar -C "$dir" --sort=name -cf - .
                      '
                    '';
                    "k8up.io/file-extension" = ".tar";
                  };
                  containers.paperless = {
                    image = import "${self}/images/paperless-ngx";
                    securityContext = security.container;
                    inherit probes;
                    env = {
                      PAPERLESS_URL = "https://${host}";
                      PAPERLESS_COOKIE_SECURE = "true";
                      PAPERLESS_TIME_ZONE = "America/New_York";
                      PAPERLESS_SECRET_KEY = secretRef "paperless" "secret-key";
                      PAPERLESS_ADMIN_USER = "admin";
                      PAPERLESS_ADMIN_PASSWORD = secretRef "paperless" "admin-password";

                      PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
                      # To add a user without opening signups, grant them access to the Pocket ID
                      # client and create their Paperless account with the desired permissions.
                      # Set both login flags below to false and redeploy. Have them log in locally
                      # and link Pocket ID under My Profile, then verify SSO before restoring both.
                      PAPERLESS_DISABLE_REGULAR_LOGIN = "true";
                      PAPERLESS_REDIRECT_LOGIN_TO_SSO = "true";
                      PAPERLESS_SOCIALACCOUNT_ALLOW_SIGNUPS = "false";
                      OIDC_CLIENT_ID = secretRef "paperless-oidc" "client-id";
                      OIDC_CLIENT_SECRET = secretRef "paperless-oidc" "client-secret";
                      PAPERLESS_SOCIALACCOUNT_PROVIDERS = {
                        # Kubelet expands references only to previously defined env vars.
                        dependsOn = [
                          "OIDC_CLIENT_ID"
                          "OIDC_CLIENT_SECRET"
                        ];
                        value = builtins.toJSON {
                          openid_connect.APPS = [
                            {
                              provider_id = "pocket-id";
                              name = "Pocket ID";
                              client_id = "$(OIDC_CLIENT_ID)";
                              secret = "$(OIDC_CLIENT_SECRET)";
                              settings = {
                                server_url = "https://pocket-id.praarthana.space";
                                token_auth_method = "client_secret_basic";
                                oauth_pkce_enabled = true;
                              };
                            }
                          ];
                        };
                      };

                      PAPERLESS_DBENGINE = "postgresql";
                      PAPERLESS_DBHOST = "${dbClusterName}-rw";
                      PAPERLESS_DBNAME = "app";
                      PAPERLESS_DBUSER = secretRef "${dbClusterName}-app" "username";
                      PAPERLESS_DBPASS = secretRef "${dbClusterName}-app" "password";
                      PAPERLESS_REDIS = "redis://paperless-valkey:6379";

                      PAPERLESS_TIKA_ENABLED = "true";
                      PAPERLESS_TIKA_ENDPOINT = "http://paperless-tika:9998";
                      PAPERLESS_TIKA_GOTENBERG_ENDPOINT = "http://paperless-gotenberg:3000";
                      # Remote NFS writes do not reliably trigger inotify events.
                      PAPERLESS_CONSUMER_POLLING_INTERVAL = "60";
                      PAPERLESS_OCR_LANGUAGE = "eng";
                      PAPERLESS_TASK_WORKERS = "2";
                      PAPERLESS_THREADS_PER_WORKER = "2";
                    };
                    resources = {
                      requests = {
                        cpu = "250m";
                        memory = "512Mi";
                      };
                      limits.memory = "3Gi";
                    };
                  };
                };

                valkey = {
                  strategy = "Recreate";
                  containers.valkey = {
                    image = import "${self}/images/valkey";
                    securityContext = security.container;
                    inherit probes;
                    resources = {
                      requests = {
                        cpu = "25m";
                        memory = "64Mi";
                      };
                      limits.memory = "512Mi";
                    };
                  };
                };

                tika.containers.tika = {
                  image = import "${self}/images/tika";
                  securityContext = security.container // {
                    runAsUser = 35002;
                    runAsGroup = 35002;
                  };
                  inherit probes;
                  resources = {
                    requests = {
                      cpu = "100m";
                      memory = "256Mi";
                    };
                    limits.memory = "1Gi";
                  };
                };

                gotenberg.containers.gotenberg = {
                  image = import "${self}/images/gotenberg";
                  securityContext = security.container // {
                    runAsUser = 1001;
                    runAsGroup = 1001;
                  };
                  inherit probes;
                  # Match upstream's restrictions on external content in email conversions.
                  args = [
                    "gotenberg"
                    "--chromium-disable-javascript=true"
                    "--chromium-allow-list=^file:///tmp/.*"
                  ];
                  resources = {
                    requests = {
                      cpu = "100m";
                      memory = "256Mi";
                    };
                    limits.memory = "2Gi";
                  };
                };
              };

              service = {
                webdav = {
                  controller = "webdav";
                  ports.http.port = webdavPort;
                };
                paperless = {
                  controller = "paperless";
                  ports.http = { inherit port; };
                };
                valkey = {
                  controller = "valkey";
                  ports.redis.port = 6379;
                };
                tika = {
                  controller = "tika";
                  ports.http.port = 9998;
                };
                gotenberg = {
                  controller = "gotenberg";
                  ports.http.port = 3000;
                };
              };

              persistence = {
                data = paperlessMount "data";
                media = paperlessMount "media";
                consume = lib.recursiveUpdate (paperlessMount "consume") {
                  advancedMounts.webdav.webdav = [ { path = "/data"; } ];
                };
                webdav-config = {
                  type = "configMap";
                  identifier = "webdav";
                  advancedMounts.webdav.webdav = [ { path = "/etc/webdav"; } ];
                };
                # Stage PUT bodies outside the directory watched by Paperless.
                webdav-tmp = {
                  type = "emptyDir";
                  advancedMounts.webdav.webdav = [ { path = "/tmp"; } ];
                };
                export = paperlessMount "export";
                valkey = {
                  existingClaim = "paperless-valkey";
                  advancedMounts.valkey.valkey = [ { path = "/data"; } ];
                };
              };
            };
          };

          httpRoutes.paperless.spec = httpsRoute host "paperless" port;
          httpRoutes.paperless-webdav.spec = httpsRoute "scan.praarthana.space" "paperless-webdav" webdavPort;
        };
      };
    };
}
