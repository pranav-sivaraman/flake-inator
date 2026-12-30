{
  inputs,
  lib,
  config,
  ...
}:
let
  prodModules = builtins.attrValues config.flake.nixidyModules;

  loadImage = name: builtins.fromJSON (builtins.readFile "${inputs.self}/images/${name}.json");

  mkEnv =
    pkgs: modules:
    let
      baseModule = _: {
        # Application layout: which nixidy app renders to which repo folder.
        applications = {
          infrastructure = {
            namespace = "flux-system";
            output.path = "infrastructure/controllers";
          };
          cluster = {
            namespace = "flux-system";
            output.path = "clusters/prod";
          };
        };

        nixidy.chartsDir = "${inputs.self}/charts";
        nixidy.appOfApps.name = "__argocd";
        nixidy.target.repository = "https://github.com/pranav-sivaraman/flake-inator";
        nixidy.target.branch = "main";
      };
    in
    inputs.nixidy.lib.mkEnvs {
      inherit pkgs;
      envs.prod.modules = [ baseModule ] ++ modules;
      extraSpecialArgs.cluster = config.cluster;
    };
in
{
  options.flake.nixidyModules = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.deferredModule;
    default = { };
  };

  options.cluster = {
    apiHost = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Kubernetes API server address exposed to cluster components.";
    };

    lanInterface = lib.mkOption {
      type = lib.types.str;
      default = "eno2";
      description = "LAN interface used for Cilium L2 announcements.";
    };

    gatewayIP = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.200";
      description = "VIP assigned to the shared Cilium Gateway.";
    };

    kubeletDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/kubelet";
      description = "Kubelet root directory used by k3s on cluster nodes.";
    };

    sync = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "OCI artifact repository URL for Flux cluster sync (null disables sync).";
      };
      ref = lib.mkOption {
        type = lib.types.str;
        default = "prod";
        description = "OCI artifact tag or digest reference for Flux cluster sync.";
      };
      path = lib.mkOption {
        type = lib.types.str;
        default = "clusters/prod";
        description = "Path within the OCI artifact containing the root Kustomization.";
      };
      pullSecret = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Kubernetes Secret name for pulling private OCI artifacts.";
      };
    };
  };

  config = {
    flake.nixidyEnvs = lib.genAttrs config.systems (
      system: mkEnv inputs.nixpkgs.legacyPackages.${system} prodModules
    );

    flake.lib.image = loadImage;

    # Some charts only accept repository:tag, without a separate digest field.
    flake.lib.imageWithDigestTag =
      name:
      let
        image = loadImage name;
      in
      {
        inherit (image) repository;
        tag = "${image.tag}@${image.digest}";
      };

    flake.lib.imageRef =
      name:
      let
        image = inputs.self.lib.imageWithDigestTag name;
      in
      "${image.repository}:${image.tag}";

    flake.lib.security = {
      # Alpine's built-in "users" group, independent of the pod's runtime GID.
      alpineUsersGid = 100;

      pod = {
        runAsNonRoot = true;
        runAsUser = 1000;
        runAsGroup = 1000;
        fsGroup = 1000;
        seccompProfile.type = "RuntimeDefault";
      };

      container = {
        allowPrivilegeEscalation = false;
        capabilities.drop = [ "ALL" ];
        seccompProfile.type = "RuntimeDefault";
      };
    };

    flake.lib.mkKubernetesGitops =
      {
        pkgs,
        extraModules ? [ ],
      }:
      (mkEnv pkgs (prodModules ++ extraModules)).prod.environmentPackage;

    perSystem = { pkgs, ... }: {
      packages.kubernetes-gitops = (mkEnv pkgs prodModules).prod.environmentPackage;
    };
  };
}
