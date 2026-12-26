{ inputs, ... }: {
  flake.modules.nixos.remote-unlock =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      network = config.boot.initrd.network;
      # Unlock keys are copied to the unencrypted ESP. Keep them separate from the
      # machine identity in /persist. If /state is lost, verify the new keys before unlocking.
      keyDir = "/var/lib/initrd-ssh";
      storageDir = "/state${keyDir}";

      # Match OpenSSH's defaults, but never put the running system's keys in the initrd.
      hostKeys = map (
        key:
        key
        // {
          path = "${keyDir}/${baseNameOf key.path}";
        }
      ) options.services.openssh.hostKeys.default;

      ensureHostKeys = pkgs.writeShellApplication {
        name = "ensure-initrd-ssh-host-keys";
        # Before Userborn creates passwd and nscd starts, ssh-keygen needs
        # nss-systemd to resolve UID 0 directly in the install chroot.
        runtimeEnv.LD_LIBRARY_PATH = config.system.nssModules.path;
        runtimeInputs = [
          pkgs.coreutils
          pkgs.util-linuxMinimal
          config.services.openssh.package
        ];
        text = ''
          mountpoint -q /state || { echo "/state is not mounted" >&2; exit 1; }
          # TODO: Investigate upstream support for preservation mounts during nixos-install.
          # nixos-enter's private mount namespace lasts through initrd secret copying.
          if [[ ''${NIXOS_ENTER_REEXEC:-} == 1 && ''${NIXOS_INSTALL_BOOTLOADER:-} == 1 ]] \
              && ! mountpoint -q ${keyDir}; then
            install -dm700 ${storageDir} ${keyDir}
            mount --bind ${storageDir} ${keyDir}
          fi

          # Never generate a replacement identity on the disposable root.
          if [[ ! ${keyDir} -ef ${storageDir} ]]; then
            echo "${keyDir} is not backed by ${storageDir}" >&2
            exit 1
          fi

          umask 077
          tmp=$(mktemp -d ${keyDir}/.keygen.XXXXXXXX)
          trap 'rm -rf "$tmp"' EXIT

          ${lib.concatMapStrings (key: ''
            if [[ ! -e ${key.path} ]]; then
              ssh-keygen -q -t ${key.type} ${lib.optionalString (key ? bits) "-b ${toString key.bits}"} \
                -N "" -C "" -f "$tmp/key"
              mv "$tmp/key.pub" ${key.path}.pub
              mv "$tmp/key" ${key.path}
            fi
            chmod 600 ${key.path}
            ssh-keygen -y -P "" -f ${key.path} >/dev/null
          '') hostKeys}
        '';
      };
    in
    {
      imports = [ inputs.preservation.nixosModules.preservation ];

      # TODO: Investigate an upstream-supported hook before initrd secrets are appended.
      options.system.build.installBootLoader = lib.mkOption {
        apply =
          installer:
          if network.enable && network.ssh.enable then
            pkgs.writeShellScript "install-bootloader-with-initrd-ssh" ''
              set -e
              ${lib.getExe ensureHostKeys}
              exec ${installer} "$@"
            ''
          else
            installer;
      };

      config.preservation.preserveAt."/state".directories =
        lib.mkIf (network.enable && network.ssh.enable)
          [
            {
              directory = keyDir;
              mode = "0700";
            }
          ];

      config.boot.initrd.network = {
        enable = true;
        ssh = {
          enable = true;
          port = lib.mkDefault 2222;
          hostKeys = map (key: key.path) hostKeys;
          extraConfig = ''
            ForceCommand /bin/systemctl default
            DisableForwarding yes
          '';
        };
      };
    };
}
