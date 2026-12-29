{ inputs, self, ... }:
let
  stateDir = "/var/lib/nix-store-csi";
in
{
  flake.nixidyModules.nix-store-csi =
    { charts, cluster, lib, ... }:
    let
      chart = charts.nix-store-csi;
      # Upstream uses the Cargo package name and version for the preloaded image.
      driver = (lib.importTOML "${inputs.nix-store-csi}/rust/Cargo.toml").package;
    in
    {
      applications.infrastructure.resources.helmReleases.nix-store-csi =
        assert lib.assertMsg (chart.version == driver.version)
          "nix-store-csi chart ${chart.version} must match the preloaded driver ${driver.version}";
        self.lib.mkHelmRelease {
          inherit chart;
          namespace = "kube-system";

          spec.values = {
            inherit stateDir;
            inherit (cluster) kubeletDir;
            image = {
              repository = driver.name;
              tag = driver.version;
              pullPolicy = "Never";
            };
          };
        };
    };

  flake.modules.nixos.k3s-nix-store-csi =
    { pkgs, ... }:
    let
      csi = inputs.nix-store-csi.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      preservation.preserveAt."/state".directories = [ stateDir ];

      services.k3s.images = [
        csi.csi-image
        csi.runner-image
      ];
    };
}
