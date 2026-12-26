_: {
  flake.modules.nixos.system = {
    programs.nix-ld.enable = true;
    time.timeZone = "America/New_York";
    system.stateVersion = "27.05";
  };
}
