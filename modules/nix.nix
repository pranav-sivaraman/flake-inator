let
  sharedNixConfig = { config, ... }: {
    enable = true;
    channel.enable = false;
    gc = {
      automatic = true;
      options = "--delete-older-than 30d";
    };
    optimise.automatic = config.nix.enable;
    settings.experimental-features = [
      "nix-command"
      "flakes"
      "ca-derivations"
    ];
  };
in
{
  flake.modules.nixos.nix = { config, ... }: {
    nixpkgs.config = {
      allowUnfree = true;
      permittedInsecurePackages = [ "firefox-esr-140-bin-unwrapped-140.17.0esr" ];
    };
    nix = sharedNixConfig { inherit config; } // {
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
