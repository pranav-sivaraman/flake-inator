{
  flake.modules.homeManager.neovim =
    { pkgs, ... }:
    {
      programs.nvf.settings.vim = {
        treesitter = {
          enable = true;
          fold = true;
          grammars = with pkgs.vimPlugins.nvim-treesitter.grammarPlugins; [
            llvm
            ninja
            ssh_config
            mlir
            cuda
            fortran
            csv
            tcl
            dockerfile
            ledger
          ];
        };
      };
    };
}
