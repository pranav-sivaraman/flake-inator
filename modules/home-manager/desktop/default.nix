{
  flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        slack
        zotero
      ];

      programs = {
        discord.enable = true;
        obsidian.enable = true;
      };
    };
}
