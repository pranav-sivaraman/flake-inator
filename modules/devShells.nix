_: {
  perSystem = { pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        flake-edit
        age
        sops
        cf
        fluxcd
        kubectl
        k9s
        renovate
      ];
    };
  };
}
