{ inputs, ... }:
{
  flake.modules.homeManager.neovim = {
    imports = [ inputs.nvf.homeModules.default ];

    programs.nvf = {
      enable = true;
      defaultEditor = true;
    };
  };
}
