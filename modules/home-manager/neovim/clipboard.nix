{ inputs, ... }:
{
  flake.modules.homeManager.neovim = {
    programs.nvf.settings.vim = {
      luaConfigRC.osc52-clipboard = inputs.nvf.lib.nvim.dag.entryAnywhere ''
        local o = vim.o

        -- Disable clipboard integration to avoid OSC52 timeout
        o.clipboard = "unnamedplus"
      '';
    };
  };
}
