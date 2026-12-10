{ inputs, ... }:
{

  flake-file.inputs.llm-agents = {
    url = "github:numtide/llm-agents.nix";
  };

  flake.modules.homeManager.default =
    { config, pkgs, ... }:
    {
      home = {
        sessionVariables = {
          PI_OFFLINE = "1";
        };
      };

      programs = {
        pi-coding-agent = {
          enable = true;
          package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi;
          configDir = "${config.xdg.configHome}/pi/agent";
          settings = {
            defaultProvider = "openrouter";
            defaultModel = "deepseek/deepseek-v4.1-flash-1017";
            packages = [
              "npm:@earendil-works/pi-voice"
              "git:github.com/koaning/pi-marimo"
              "git:github.com/koaning/pi-viewer@release"
            ];
          };
          extraPackages = with pkgs; [
            ffmpeg
            firefox-devtools-mcp
            nodejs
          ];
        };
      };
    };
}
