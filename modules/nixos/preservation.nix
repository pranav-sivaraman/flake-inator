{ inputs, ... }: {
  flake.modules.nixos.preservation = {
    imports = [ inputs.preservation.nixosModules.preservation ];

    # Both datasets survive root rollback. Choose by what a restore needs:
    # - /state: local data we can lose or regenerate.
    # - /persist: data and identities to snapshot and restore together.
    #
    # Declare service-specific paths in the owning module. Keep applications on
    # standard FHS paths and let Preservation bind-mount the backing storage.
    # Use stage 2 by default; document why any path needs inInitrd.
    preservation = {
      enable = true;

      preserveAt."/state" = {
        directories = [
          "/var/lib/systemd/coredump"
          "/var/log"
        ];

        files = [
          {
            # systemd-random-seed runs early and must create the seed itself.
            # Link it before stage 2 rather than bind-mounting an empty file.
            file = "/var/lib/systemd/random-seed";
            how = "symlink";
            inInitrd = true;
            configureParent = true;
          }
        ];
      };

      preserveAt."/persist".directories = [ "/home" ];
    };
  };
}
