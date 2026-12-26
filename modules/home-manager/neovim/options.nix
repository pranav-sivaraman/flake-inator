{
  flake.modules.homeManager.neovim = {
    programs.nvf.settings.vim = {
      globals.maplocalleader = " ";
      undoFile.enable = true;
      options = {
        tabstop = 2;
        shiftwidth = 2;
        smartindent = true;
        shada = "!,'100,<50,s10,h";
        foldlevel = 99;
        foldlevelstart = 99;
      };
    };
  };
}
