_: {
  flake.modules.nixos.perlless = { modulesPath, ... }: {
    imports = [
      (modulesPath + "/profiles/perlless.nix")
    ];
  };
}
