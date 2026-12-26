{
  flake.modules.homeManager.neovim = {
    programs.nvf.settings.vim = {
      utility = {
        motion.flash-nvim.enable = true;
        smart-splits = {
          enable = true;
        };
      };
    };
  };
}
