{ inputs, ... }: {
  flake.modules.nixos.init =
    { config, ... }:
    {
      imports = [ inputs.preservation.nixosModules.preservation ];

      system.nixos-init.enable = true;
      system.etc.overlay = {
        enable = true;
        mutable = false;
      };

      # TODO: Upstream this to the NixOS systemd-boot module.
      # Provide the entry token before bootctl runs with read-only /etc.
      environment.etc."kernel/entry-token" = {
        text = "${config.system.nixos.distroId}\n";
        mode = "0444";
      };

      services.userborn = {
        enable = true;
        importLegacyState = false;
      };
      users.mutableUsers = false;

      preservation.preserveAt."/persist" = {
        directories = [
          {
            # Userborn runs before stage 2 preservation mounts. Restore its account
            # files first so dynamic UIDs/GIDs still match ownership of restored data.
            directory = "/var/lib/nixos";
            inInitrd = true;
          }
        ];

        files = [
          {
            # PID 1 reads the machine ID as it switches to the real root.
            file = "/etc/machine-id";
            inInitrd = true;
          }
        ];
      };

      # An empty machine-id would skip systemd's ConditionFirstBoot units.
      boot.initrd.systemd.tmpfiles.settings.preservation."/sysroot/persist/etc/machine-id".f.argument =
        "uninitialized";
    };
}
