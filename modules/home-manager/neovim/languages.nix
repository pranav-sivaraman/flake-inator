{
  flake.modules.homeManager.neovim = {
    programs.nvf.settings.vim = {
      lsp.servers.rust-analyzer.settings."rust-analyzer" = {
        files.excludeDirs = [ ".direnv" ];
        check.command = "clippy";
      };

      languages = {
        enableTreesitter = true;
        enableFormat = true;

        python = {
          enable = true;
          format.type = [ "ruff" ];
          lsp.servers = [ "pyrefly" ];
        };

        nix = {
          enable = true;
          format.type = [ "nixfmt" ];
          lsp.servers = [ "nixd" ];
        };

        assembly.enable = true;
        bash.enable = true;
        hcl.enable = true;
        make.enable = true;
        cmake.enable = true;
        clang.enable = true;
        rust.enable = true;
        markdown.enable = true;
        typst.enable = true;
        toml.enable = true;
        lua.enable = true;
        yaml.enable = true;
        lean.enable = true;
      };
    };
  };
}
