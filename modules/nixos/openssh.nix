_: {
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

      hostPersistenceAvailable = options ? disko.devices && options ? preservation;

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
      config = lib.mkMerge [
        {
          services.openssh.enable = lib.mkDefault true;

          services.openssh.settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "prohibit-password";
          };
        }

        (lib.optionalAttrs hostPersistenceAvailable {
          # OpenSSH host keys live outside the rolled-back root.
          disko.devices.zpool.rpool.datasets."safe/persist/openssh" =
            lib.mkIf (config.preservation.enable && cfg.enable)
              {
                type = "zfs_fs";
                mountpoint = keyDir;
              };

          services.openssh.hostKeys = lib.mkIf config.preservation.enable (lib.mkDefault hostKeys);

          # Bake compatibility links into read-only /etc only for the relocated defaults.
          environment.etc = lib.mkIf (config.preservation.enable && cfg.enable && cfg.hostKeys == hostKeys) (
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
        })
      ];
    };
}
