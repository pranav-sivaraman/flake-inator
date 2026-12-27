{ self, ... }: {
  flake.modules.nixos.default = {
    imports = with self.modules.nixos; [
      bootloader
      home-manager
      init
      networking
      nix
      openssh
      # perlless
      preservation
      psivaram
      remote-unlock
      rollback
      sops
      system
      systemd
      zfs
    ];
  };
}
