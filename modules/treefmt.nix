{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem = {
    treefmt = {
      programs = {
        nixfmt.enable = true;
        deadnix.enable = true;
        statix.enable = true;
        shfmt.enable = true;
        yamlfmt.enable = true;
        zizmor.enable = true;
        prettier.enable = true;
        flake-edit = {
          enable = true;
          noLock = true;
        };
      };
    };
  };
}
