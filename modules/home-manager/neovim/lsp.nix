{
  flake.modules.homeManager.neovim =
    { lib, pkgs, ... }:
    {
      programs.nvf.settings.vim = {
        diagnostics = {
          enable = true;
          config.virtual_lines = true;
        };

        lsp = {
          enable = true;
          formatOnSave = true;
          inlayHints.enable = true;

          servers.mojo = {
            cmd = [ (lib.getExe' pkgs.mojo-bin "mojo-lsp-server") ];
            filetypes = [ "mojo" ];
            root_markers = [ ".git" ];
          };
        };
      };
    };
}
