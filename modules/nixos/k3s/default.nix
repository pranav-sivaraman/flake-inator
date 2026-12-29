{ inputs, self, ... }:
{
  flake.modules.nixos.k3s =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      isServer = config.services.k3s.role == "server";

      # See https://docs.k3s.io/security/hardening-guide#api-server-audit-configuration
      auditPolicy = pkgs.writeText "k3s-audit-policy.yaml" (
        lib.generators.toYAML { } {
          apiVersion = "audit.k8s.io/v1";
          kind = "Policy";
          rules = [
            { level = "Metadata"; }
          ];
        }
      );

      # See https://docs.k3s.io/security/hardening-guide#control-129
      # See https://docs.k3s.io/security/hardening-guide#pod-security
      admissionConfig = pkgs.writeText "k3s-admission-config.yaml" (
        lib.generators.toYAML { } {
          apiVersion = "apiserver.config.k8s.io/v1";
          kind = "AdmissionConfiguration";
          plugins = [
            {
              name = "EventRateLimit";
              configuration = {
                apiVersion = "eventratelimit.admission.k8s.io/v1alpha1";
                kind = "Configuration";
                limits = [
                  {
                    type = "Namespace";
                    qps = 50;
                    burst = 100;
                    cacheSize = 2000;
                  }
                  {
                    type = "Server";
                    qps = 1000;
                    burst = 2000;
                    cacheSize = 2000;
                  }
                ];
              };
            }
            # See https://docs.k3s.io/security/hardening-guide#pod-security
            {
              name = "PodSecurity";
              configuration = {
                apiVersion = "pod-security.admission.config.k8s.io/v1beta1";
                kind = "PodSecurityConfiguration";
                defaults = {
                  enforce = "restricted";
                  enforce-version = "latest";
                  audit = "restricted";
                  audit-version = "latest";
                  warn = "restricted";
                  warn-version = "latest";
                };
                exemptions = {
                  usernames = [ ];
                  runtimeClasses = [ ];
                  namespaces = [
                    "kube-system"
                    "openebs"
                    "democratic-csi"
                  ];
                };
              };
            }
          ];
        }
      );

      commonConfig = {
        # See https://docs.k3s.io/security/hardening-guide#ensure-protect-kernel-defaults-is-set
        protect-kernel-defaults = true;

        # See https://docs.k3s.io/security/hardening-guide#configuration-for-kubernetes-components
        kubelet-arg = [
          "streaming-connection-idle-timeout=5m"

          # TODO: check whether this cipher list needs updating for current K3s/kubelet.
          "tls-cipher-suites=TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305,TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
        ];
      };

      serverConfig = commonConfig // {
        # See https://docs.k3s.io/security/hardening-guide#configuration-for-kubernetes-components
        secrets-encryption = true;

        # Moved from extraFlags.
        flannel-backend = "none";
        disable-network-policy = true;
        disable-kube-proxy = true;
        write-kubeconfig = "/var/lib/rancher/k3s/k3s.yaml";

        kube-apiserver-arg = [
          # See https://docs.k3s.io/security/hardening-guide#control-129
          "enable-admission-plugins=NodeRestriction,EventRateLimit"

          # See https://docs.k3s.io/security/hardening-guide#pod-security
          "admission-control-config-file=${admissionConfig}"

          # See https://docs.k3s.io/security/hardening-guide#api-server-audit-configuration
          "audit-log-path=/var/lib/rancher/k3s/server/logs/audit.log"
          "audit-policy-file=${auditPolicy}"
          "audit-log-maxage=30"
          "audit-log-maxbackup=10"
          "audit-log-maxsize=100"
          "service-account-extend-token-expiration=false"
        ];

        # See https://docs.k3s.io/security/hardening-guide#configuration-for-kubernetes-components
        kube-controller-manager-arg = [
          "terminated-pod-gc-threshold=100"
        ];
      };
    in
    {
      imports = [
        inputs.preservation.nixosModules.preservation
        self.modules.nixos.k3s-cilium
        self.modules.nixos.k3s-flux
        self.modules.nixos.k3s-nix-store-csi
        self.modules.nixos.k3s-openebs-zfs
        inputs.sops-nix.nixosModules.sops
      ];

      sops.secrets."k3s/token" = { };

      services.k3s = {
        enable = true;
        tokenFile = lib.mkDefault config.sops.secrets."k3s/token".path;
        configPath = pkgs.writeText "k3s-config.yaml" (
          lib.generators.toYAML { } (if isServer then serverConfig else commonConfig)
        );
        disable = lib.optionals isServer [
          # Storage is provided by openebs-zfs; don't ship the local-path provisioner.
          "local-storage"
          # Cilium provides Gateway API resources and LoadBalancer IPs.
          "traefik"
          "servicelb"
        ];
      };

      # Rootful k3s hardcodes /etc/rancher/node for node password/id.
      # Create the directory in the immutable /etc image so Preservation can
      # bind-mount the persisted copy from /persist over it.
      environment.etc."rancher/node/.keep".text = "";

      # Standard kubeconfig path via immutable /etc, real file in data dir.
      environment.etc."rancher/k3s/k3s.yaml" = lib.mkIf isServer {
        source = "/var/lib/rancher/k3s/k3s.yaml";
        mode = "direct-symlink";
      };

      boot.kernel.sysctl = {
        "net.ipv4.ip_forward" = 1;
        # See https://docs.k3s.io/security/hardening-guide#host-level-requirements
        # See https://docs.k3s.io/security/hardening-guide#set-kernel-parameters
        # Kubelet defaults required by --protect-kernel-defaults.
        "vm.panic_on_oom" = 0;
        "vm.overcommit_memory" = 1;
        "kernel.panic" = 10;
        "kernel.panic_on_oops" = 1;
      };

      # NFS clients (CSI node plugin) may mount volumes on any node.
      boot.supportedFilesystems = [ "nfs" ];

      # See https://docs.k3s.io/security/hardening-guide#api-server-audit-configuration
      systemd.tmpfiles.rules = lib.mkIf isServer [
        "d /var/lib/rancher/k3s/server/logs 0700 root root -"
      ];

      # Deferred hardening items:
      # - PKI cert permissions: https://docs.k3s.io/security/hardening-guide#control-1120
      # - AlwaysPullImages: https://docs.k3s.io/security/hardening-guide#control-1211
      # - request-timeout: https://docs.k3s.io/security/hardening-guide#control-1221
      # - pod-max-pids: https://docs.k3s.io/security/hardening-guide#control-4213
      # - automountServiceAccountToken: https://docs.k3s.io/security/hardening-guide#control-515

      # /var/lib/rancher/k3s is its own dataset.
      disko.devices.zpool.rpool.datasets."safe/persist/k3s" = {
        type = "zfs_fs";
        mountpoint = "/var/lib/rancher/k3s";
      };

      preservation.preserveAt."/persist".directories = [
        {
          directory = "/etc/rancher/node";
          mode = "0700";
        }
      ];

      networking.firewall.allowedTCPPorts = [
        10250
      ] # kubelet
      ++ lib.optional isServer 6443; # kube-apiserver
    };
}
