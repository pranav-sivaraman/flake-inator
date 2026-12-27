{ inputs, self, ... }:
{
  flake.modules.nixos.k3s =
    { config, lib, ... }:
    let
      isServer = config.services.k3s.role == "server";
    in
    {
      imports = [
        inputs.preservation.nixosModules.preservation
        self.modules.nixos.k3s-cilium
        self.modules.nixos.k3s-flux
        self.modules.nixos.k3s-openebs-zfs
        inputs.sops-nix.nixosModules.sops
      ];

      sops.secrets."k3s/token" = { };

      services.k3s = {
        enable = true;
        tokenFile = lib.mkDefault config.sops.secrets."k3s/token".path;
        extraFlags = lib.optionals isServer [
          "--write-kubeconfig=/var/lib/rancher/k3s/k3s.yaml"
        ];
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

      boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

      # NFS clients (CSI node plugin) may mount volumes on any node.
      boot.supportedFilesystems = [ "nfs" ];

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
