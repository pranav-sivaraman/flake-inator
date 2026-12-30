{ inputs, ... }:
{
  flake.modules.nixos.k3s-nix-store-csi =
    { pkgs, ... }:
    let
      csi = inputs.nix-store-csi.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      services.k3s.images = [
        csi.csi-image
        csi.runner-image
      ];
    };
}
