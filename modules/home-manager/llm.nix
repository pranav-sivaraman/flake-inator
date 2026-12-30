{ inputs, ... }:
{
  flake.modules.homeManager.llm =
    { config, pkgs, ... }:
    {
      home.sessionVariables.PI_OFFLINE = "1";

      programs.pi-coding-agent = {
        enable = true;
        package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi;
        configDir = "${config.xdg.configHome}/pi/agent";
        context = ./pi-context.md;
        settings = rec {
          defaultProvider = "opencode-go";
          defaultModel = "deepseek-v4.1-flash";
          subagents.defaultModel = "${defaultProvider}/${defaultModel}";
          subagents.defaultInheritGlobalContext = true;
          packages = [
            "npm:@earendil-works/pi-voice"
            "npm:pi-web-access"
            "npm:pi-subagents"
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
}
