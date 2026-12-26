{
  flake.modules.darwin.homebrew = {
    homebrew = {
      enable = true;
      casks = [
        "flux-app"
        "yubico-authenticator"
        "rex-app"
        "kobo"
        "tailscale-app"
        "steam"
        "prismlauncher"
      ];
      onActivation = {
        cleanup = "uninstall";
        autoUpdate = true;
        upgrade = true;
      };
    };
  };
}
