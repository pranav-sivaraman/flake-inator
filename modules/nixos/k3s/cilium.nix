{ inputs, config, ... }:
let
  inherit (config.cluster) gatewayIP;

  mkCiliumValues =
    { k8sServiceHost }:
    {
      operator = {
        replicas = 1;
        rollOutPods = true;
      };
      ipam.operator.clusterPoolIPv4PodCIDRList = [ "10.42.0.0/16" ];
      kubeProxyReplacement = true;
      gatewayAPI.enabled = true;
      # Avoid a same-node Gateway hairpin timeout between Envoy and the backend.
      # Client IPs still reach the gateway via X-Forwarded-For.
      # https://github.com/cilium/cilium/issues/48045
      envoy.useOriginalSourceAddress = false;
      l2announcements.enabled = true;
      k8sClientRateLimit = {
        qps = 20;
        burst = 40;
      };
      rollOutCiliumPods = true;
      inherit k8sServiceHost;
      k8sServicePort = 6443;
      routingMode = "native";
      ipv4NativeRoutingCIDR = "10.42.0.0/16";
      autoDirectNodeRoutes = true;
      bpf = {
        masquerade = true;
        datapathMode = "netkit";
      };
      sysctlfix.enabled = false;
    };
in
{
  flake.modules.nixos.k3s-cilium =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      isServer = config.services.k3s.role == "server";
      bootstrap = import ./_bootstrap.nix { inherit pkgs lib; };

      k8sServiceHost =
        if config.services.k3s.nodeIP != null then
          config.services.k3s.nodeIP
        else
          config.networking.primaryIPAddress
            or (throw "services.k3s.nodeIP must be set for Cilium k8sServiceHost");
    in
    {
      imports = [ inputs.preservation.nixosModules.preservation ];

      config = lib.mkMerge [
        # Needed on every k3s node (servers and agents).
        {
          # Immutable /etc: mountpoint for preservation.
          environment.etc."cni/net.d/.keep".text = "";

          preservation.preserveAt."/persist".directories = [ "/etc/cni/net.d" ];
          preservation.preserveAt."/state".directories = [ "/opt/cni/bin" ];

          boot.kernel.sysctl = {
            "net.ipv4.conf.all.rp_filter" = 0;
            "net.ipv4.conf.lxc*.rp_filter" = 0;
            "net.ipv4.conf.cilium_*.rp_filter" = 0;
          };

          networking.firewall = {
            allowedTCPPorts = [ 4240 ]; # Cilium health checks
            # Cilium's TPROXY mark selects the local proxy routing table. For
            # Gateway traffic, check the source route without that mark instead.
            extraReversePathFilterRules = ''
              meta mark 0x200 ip daddr ${gatewayIP} tcp dport { 80, 443 } fib saddr oif exists accept
            '';
            extraInputRules = ''
              ip daddr ${gatewayIP} tcp dport { 80, 443 } accept
            '';
          };

          # Cilium installs routes and policy rules from userspace; keep
          # systemd-networkd from purging them on link reconfiguration.
          systemd.network.config.networkConfig = {
            ManageForeignRoutes = false;
            ManageForeignRoutingPolicyRules = false;
          };
        }

        # Cluster setup only needed on servers.
        (lib.mkIf isServer (
          let
            ciliumChart = (inputs.nixhelm.charts { inherit pkgs; }).cilium.cilium;
            ciliumValues = mkCiliumValues { inherit k8sServiceHost; };
          in
          {
            services.k3s.extraFlags = [
              "--flannel-backend=none"
              "--disable-network-policy"
              "--disable-kube-proxy"
            ];

            system.services.k3s-bootstrap-cilium = bootstrap.mkK3sBootstrap {
              name = "k3s-bootstrap-cilium";
              description = "Bootstrap Cilium Helm release";
              namespace = "kube-system";
              release = "cilium";
              guard = "daemonset cilium";
              runtimeInputs = [ pkgs.cilium-cli ];
              configData = {
                chart.source = ciliumChart;
                "cilium-values.yaml".text = lib.generators.toYAML { } ciliumValues;
              };
              script = { paths }: ''
                helm install cilium "${paths.chart}" \
                  --namespace kube-system \
                  --values "${paths."cilium-values.yaml"}" \
                  --timeout 300s

                cilium status --wait --wait-duration 300s --interactive=false
                kubectl -n kube-system rollout status deployment/coredns --timeout=300s
              '';
            };
          }
        ))
      ];
    };

  flake.nixidyModules.cilium =
    { cluster, ... }:
    {
      applications.infrastructure = {
        objects = [
          {
            apiVersion = "cilium.io/v2";
            kind = "CiliumLoadBalancerIPPool";
            metadata.name = "lan";
            spec.blocks = [
              {
                start = cluster.gatewayIP;
                stop = cluster.gatewayIP;
              }
            ];
          }
          {
            apiVersion = "cilium.io/v2alpha1";
            kind = "CiliumL2AnnouncementPolicy";
            metadata.name = "lan";
            spec = {
              # TODO: Revisit L2 announcements across nodes with different LAN
              # interfaces (eno2 on agentc, enp2s0 on agentn).
              interfaces = [ "^${cluster.lanInterface}$" ];
              loadBalancerIPs = true;
            };
          }
        ];

        resources = {
          ociRepositories.cilium-chart.spec = {
            interval = "1h";
            # nixhelm metadata points to the HTTP Helm repo; use OCI explicitly.
            url = "oci://quay.io/cilium/charts/cilium";
            ref.tag = inputs.nixhelm.chartsMetadata.cilium.cilium.version;
          };
          helmReleases.cilium.spec = {
            releaseName = "cilium";
            targetNamespace = "kube-system";
            storageNamespace = "kube-system";
            interval = "1h";
            chartRef = {
              kind = "OCIRepository";
              name = "cilium-chart";
            };
            values = mkCiliumValues { k8sServiceHost = cluster.apiHost; };
          };
        };
      };
    };
}
