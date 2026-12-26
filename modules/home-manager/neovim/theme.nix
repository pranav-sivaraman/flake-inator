{
  flake.modules.homeManager.neovim = {
    programs.nvf.settings.vim = {
      theme = {
        enable = true;
        name = "rose-pine";
        style = "main";
      };
    };
  };
}
