let
  sharedNixConfig = { config, lib, ... }: {
    enable = lib.mkDefault true;
    channel.enable = lib.mkDefault false;
    gc = {
      automatic = lib.mkDefault true;
      options = lib.mkDefault "--delete-older-than 30d";
    };
    optimise.automatic = lib.mkDefault config.nix.enable;
    settings.experimental-features = lib.mkDefault [
      "nix-command"
      "flakes"
      "ca-derivations"
    ];
  };
in
{
  flake.modules.nixos.nix = { config, lib, ... }: {
    nixpkgs.config = {
      allowUnfree = true;
      permittedInsecurePackages = [ "firefox-esr-140-bin-unwrapped-140.17.0esr" ];
    };
    nix = sharedNixConfig { inherit config lib; } // {
      gc.dates = "weekly";
    };
  };

  # Determinate Nix manages the installation; nix-darwin only handles the rest.
  flake.modules.darwin.nix = {
    nixpkgs.config = {
      allowUnfree = true;
      permittedInsecurePackages = [ "firefox-esr-140-bin-unwrapped-140.17.0esr" ];
    };
    nix.enable = false;
  };
}
