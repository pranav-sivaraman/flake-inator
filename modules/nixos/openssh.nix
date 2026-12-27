{ inputs, ... }: {
  flake.modules.nixos.openssh =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.openssh;
      keyDir = "/var/lib/openssh";

      hostKeys = map (
        key:
        key
        // {
          path = "${keyDir}/${baseNameOf key.path}";
        }
      ) options.services.openssh.hostKeys.default;

      keyFiles = lib.concatMap (key: [
        key.path
        "${key.path}.pub"
      ]) hostKeys;
    in
    {
      imports = [ inputs.preservation.nixosModules.preservation ];

      # OpenSSH host keys live outside the rolled-back root.
      disko.devices.zpool.rpool.datasets."safe/persist/openssh" = {
        type = "zfs_fs";
        mountpoint = keyDir;
      };

      config = lib.mkIf cfg.enable {
        services.openssh.settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "prohibit-password";
        };

        services.openssh.hostKeys = lib.mkDefault hostKeys;

        # Bake compatibility links into read-only /etc only for the relocated defaults.
        environment.etc = lib.mkIf (cfg.hostKeys == hostKeys) (
          lib.listToAttrs (
            map (
              path:
              lib.nameValuePair "ssh/${baseNameOf path}" {
                source = path;
                mode = "direct-symlink";
              }
            ) keyFiles
          )
        );
      };
    };
}
