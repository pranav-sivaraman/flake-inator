_: {
  perSystem = { pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        flake-edit
        age
        sops
        fluxcd
        kubectl
        k9s
      ];
    };
  };
}
