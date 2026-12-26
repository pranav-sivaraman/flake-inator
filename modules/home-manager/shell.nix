{ inputs, ... }:
{
  flake.modules.homeManager.shell =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      fishThemes = [
        "Rosé Pine"
        "Rosé Pine Moon"
        "Rosé Pine Dawn"
      ];

      fishThemeFiles = lib.listToAttrs (
        map (theme: {
          name = "fish/themes/${theme}.theme";
          value.source = "${inputs.rose-pine-fish}/themes/${theme}.theme";
        }) fishThemes
      );
    in
    {
      programs.fish = {
        enable = true;
        interactiveShellInit = ''
          fish_config theme choose "Rosé Pine"

          if set -q REX_BIN_DIR
              fish_add_path --path --prepend --move $REX_BIN_DIR
          end
        '';
        functions = {
          ndf = {
            description = "Run nix develop using fish";
            body = ''
              nix develop $argv --command fish
            '';
          };
        };
      };
      xdg.configFile = fishThemeFiles;

      programs.bash = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        enable = true;
        historyControl = [
          "erasedups"
          "ignorespace"
        ];
        historySize = -1;
        historyFileSize = -1;
        initExtra = ''
          if [[ $(ps -p $PPID -o comm=) != "bash" && -z $BASH_EXECUTION_STRING ]] ; then
            if shopt -q login_shell; then
              exec ${pkgs.fish}/bin/fish --login
            else
              exec ${pkgs.fish}/bin/fish
            fi
          fi
        '';
      };

      programs.zsh = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        enable = true;
        dotDir = "${config.xdg.configHome}/zsh";
        initContent = ''
          if [[ $(ps -p $PPID -o comm=) != "zsh" && -z $ZSH_EXECUTION_STRING ]] then
            if [[ -o login ]]; then
              exec ${pkgs.fish}/bin/fish --login
            else
              exec ${pkgs.fish}/bin/fish
            fi
          fi
        '';
      };
    };
}
