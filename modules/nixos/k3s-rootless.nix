{ inputs, ... }:
{
  flake.modules.nixos.k3s-rootless =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      k3sRuntimeDeps = lib.filter (p: (p.pname or "") != "shadow") pkgs.k3s.k3sRuntimeDeps;

      k3s = pkgs.symlinkJoin {
        name = "k3s-${pkgs.k3s.version}";
        paths = [ pkgs.k3s ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          rm $out/bin/k3s
          makeWrapper ${pkgs.k3s}/bin/.k3s-wrapped $out/bin/k3s \
            --inherit-argv0 \
            --prefix PATH : "/run/wrappers/bin:${lib.makeBinPath k3sRuntimeDeps}"
        '';
      };
    in
    {
      imports = [ inputs.preservation.nixosModules.preservation ];

      users.groups.k3s = { };
      users.users.k3s = {
        isSystemUser = true;
        group = "k3s";
        home = "/var/lib/rancher/k3s";
        linger = true;
        autoSubUidGidRange = true;
      };

      services.k3s = {
        enable = true;
        package = k3s;
        extraFlags = [
          "--rootless"
          "--data-dir=/var/lib/rancher/k3s"
          "--write-kubeconfig=/var/lib/rancher/k3s/k3s.yaml"
          # Storage is provided by openebs-zfs; don't ship the local-path provisioner.
          "--disable=local-storage"
        ];
      };

      # NixOS's k3s module always creates a system unit; mask it and run the
      # supported rootless user unit instead.
      systemd.services.k3s.enable = false;

      # Delegate cpu/cpuset/io/memory/pids to user managers so the rootless
      # kubelet can create cgroup v2 containers (defaults: memory pids only).
      systemd.services."user@".serviceConfig.Delegate = "cpu cpuset io memory pids";

      systemd.user.services.k3s = {
        description = "k3s (Rootless)";
        wantedBy = [ "default.target" ];
        path = [ pkgs.slirp4netns ];
        unitConfig = {
          StartLimitBurst = 3;
          StartLimitIntervalSec = "60s";
        };
        serviceConfig = {
          ExecStart = config.systemd.services.k3s.serviceConfig.ExecStart;
          Delegate = "yes";
          KillMode = "mixed";
          Restart = "always";
          RestartSec = 2;
          TimeoutSec = 0;
          LimitNOFILE = "infinity";
          LimitNPROC = "infinity";
          LimitCORE = "infinity";
          TasksMax = "infinity";
        };
      };

      # Keep the standard kubeconfig path visible through immutable /etc.
      environment.etc."rancher/k3s/k3s.yaml" = {
        source = "/var/lib/rancher/k3s/k3s.yaml";
        mode = "direct-symlink";
      };

      boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/rancher/k3s";
          user = "k3s";
          group = "k3s";
          mode = "0700";
        }
      ];
    };
}
