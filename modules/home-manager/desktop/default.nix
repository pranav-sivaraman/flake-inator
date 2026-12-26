{
  flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        slack
        # zotero # TODO renable
      ];

      programs = {
        discord.enable = true;
        obsidian.enable = true;
      };
    };
}
