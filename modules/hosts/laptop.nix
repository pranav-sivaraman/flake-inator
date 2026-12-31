{ self, inputs, ... }:
{
  flake.darwinConfigurations."Pranavs-MacBook-Air" = inputs.nix-darwin.lib.darwinSystem {
    modules = [
      self.modules.darwin.default
      {
        home-manager.users.psivaram.imports = [
          self.modules.homeManager.desktop
          self.modules.homeManager.microvm
        ];
      }
    ];
  };
}
