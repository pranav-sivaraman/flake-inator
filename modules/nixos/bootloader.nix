_: {
  flake.modules.nixos.bootloader = {
    boot.loader.systemd-boot = {
      enable = true;
      bootCounting.enable = true;
    };
  };
}
