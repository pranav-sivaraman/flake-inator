{ pkgs, lib }:
{
  mkK3sBootstrap =
    {
      name,
      description,
      namespace,
      release,
      guard,
      configData,
      script,
      after ? [ ],
      requires ? [ ],
      runtimeInputs ? [ ],
    }:
    { config, ... }:
    let
      # Map configData names to the paths the service manager exposes them at.
      paths = lib.mapAttrs (_: item: item.path) config.configData;

      runner = pkgs.writeShellApplication {
        inherit name;
        runtimeInputs = [
          pkgs.kubernetes-helm
          pkgs.kubectl
        ]
        ++ runtimeInputs;
        text = ''
          existing=$(kubectl -n ${namespace} get ${guard} --ignore-not-found -o name) || exit 1
          if [ -n "$existing" ]; then
            echo "${guard} present; skipping bootstrap."
            exit 0
          fi

          releases=$(helm -n ${namespace} list -q) || exit 1
          if printf '%s\n' "$releases" | grep -qx ${release}; then
            echo >&2 "helm release '${release}' exists but ${guard} is missing; refusing automatic upgrade"
            exit 1
          fi

          ${script { inherit paths; }}
        '';
      };
    in
    {
      inherit configData;

      process.argv = [ (lib.getExe' runner name) ];

      systemd.service = {
        inherit description;
        after = [ "k3s.service" ] ++ after;
        requires = [ "k3s.service" ] ++ requires;
        environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
        startLimitIntervalSec = 0; # retry forever, no start-rate cap
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          Restart = "on-failure";
          # RestartSec = 5 is already the modular-services default
        };
      };
    };
}
