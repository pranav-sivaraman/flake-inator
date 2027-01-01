{ self, inputs, ... }:
let
  osSettings = {
    home-manager = {
      backupFileExtension = "bak";
      useGlobalPkgs = true;
      useUserPackages = true;
    };
  };
in
{
  flake.modules.nixos.home-manager = {
    imports = [
      inputs.home-manager.nixosModules.home-manager
      osSettings
    ];
  };

  flake.modules.darwin.home-manager = {
    imports = [
      inputs.home-manager.darwinModules.home-manager
      osSettings
    ];
  };

  flake.modules.homeManager.default = {
    imports = with self.modules.homeManager; [
      cli
      llm
      neovim
      shell
      ssh
      starship
      vcs
    ];

    xdg.enable = true;
    home.stateVersion = "27.05";
    programs.home-manager.enable = true;

    # small toggles
    programs = {
      fd.enable = true;
      ripgrep.enable = true;
      fastfetch.enable = true;
      fzf.enable = true;
      gh.enable = true;
      zoxide = {
        enable = true;
        options = [
          "--cmd"
          "cd"
        ];
      };
      direnv = {
        enable = true;
        nix-direnv.enable = true;
        silent = true;
        stdlib = ''
          direnv_layout_dir() {
            echo "$PWD/.direnv/$(uname -s)-$(uname -m)"
          }
        '';
      };
    };

    home.shellAliases.sqs = "squeue -u $USER";
  };
}
