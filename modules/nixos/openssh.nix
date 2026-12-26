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

      config = lib.mkIf cfg.enable {
        services.openssh.settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "prohibit-password";
        };

        services.openssh.hostKeys = lib.mkDefault hostKeys;

        # Restore the host identity clients trust. sshd-keygen only needs it in stage 2.
        preservation.preserveAt."/persist".directories = lib.mkIf (cfg.hostKeys == hostKeys) [ keyDir ];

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
