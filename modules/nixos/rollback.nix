_: {
  flake.modules.nixos.rollback = { config, ... }: {
    boot.initrd.systemd.services.rollback = {
      description = "Rollback ZFS root to a pristine state";

      requires = [ "zfs-import-rpool.service" ];
      after = [ "zfs-import-rpool.service" ];

      requiredBy = [ "sysroot.mount" ];
      before = [ "sysroot.mount" ];

      unitConfig.DefaultDependencies = false;

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${config.boot.zfs.package}/sbin/zfs rollback -r rpool/local/root@blank";
      };
    };
  };
}
