{ self, ... }: {
  flake.modules.darwin.default = {
    imports = with self.modules.darwin; [
      home-manager
      homebrew
      nix
      psivaram
      system
    ];

    system.stateVersion = 7;
    nixpkgs.hostPlatform = "aarch64-darwin";
  };
}
