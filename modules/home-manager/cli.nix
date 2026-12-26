{ inputs, ... }:
{
  flake.modules.homeManager.cli =
    { config, pkgs, ... }:
    let
      flakePath = "${config.home.homeDirectory}/Documents/flake-inator";
    in
    {
      programs = {
        bat = {
          enable = true;
          config = {
            theme = "rose-pine";
            style = "plain";
            pager = "never";
          };
          themes = {
            rose-pine = {
              src = inputs.rose-pine-tmtheme;
              file = "dist/rose-pine.tmTheme";
            };
            rose-pine-moon = {
              src = inputs.rose-pine-tmtheme;
              file = "dist/rose-pine-moon.tmTheme";
            };
            rose-pine-dawn = {
              src = inputs.rose-pine-tmtheme;
              file = "dist/rose-pine-dawn.tmTheme";
            };
          };
        };

        btop = {
          enable = true;
          settings = {
            color_theme = "rose-pine";
            theme_background = false;
          };
          themes.rose-pine = "${inputs.rose-pine-btop}/rose-pine.theme";
        };

        eza = {
          enable = true;
          icons = "auto";
          colors = "auto";
        };
        uv = {
          enable = true;
          settings.exclude-newer = "7 days";
        };
        nh = {
          enable = true;
          flake = flakePath;
        };
        texlive = {
          enable = true;
          extraPackages = tpkgs: {
            inherit (tpkgs) scheme-full;
          };
        };
      };

      services.podman.enable = true;

      home = {
        shellAliases.cat = "bat";

        packages = with pkgs; [
          # build tooling
          sccache
          cmake
          ninja
          gnumake

          # lint / format
          fastmod
          shellcheck
          shfmt

          # nix tooling
          nix-output-monitor
          nvd

          # keys
          age-plugin-yubikey
        ];

        sessionVariables = {
          CMAKE_EXPORT_COMPILE_COMMANDS = "ON";
          CMAKE_GENERATOR = "Ninja";
          CMAKE_C_COMPILER_LAUNCHER = "sccache";
          CMAKE_CXX_COMPILER_LAUNCHER = "sccache";
          CMAKE_CUDA_COMPILER_LAUNCHER = "sccache";
        };
      };
    };
}
