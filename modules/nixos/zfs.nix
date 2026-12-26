{ inputs, lib, ... }: {
  flake.modules.nixos.zfs = {
    imports = [ inputs.disko.nixosModules.disko ];

    services.zfs = {
      trim.enable = true;
      autoScrub.enable = true;
    };

    services.zrepl = {
      enable = true;
      settings.jobs = [
        {
          name = "rpool-safe";
          type = "snap";

          filesystems = {
            "rpool/safe<" = true; # Include all descendants
            "rpool/safe" = false; # Exclude the parent itself
          };

          snapshotting = {
            type = "periodic";
            interval = "10m";
            prefix = "zrepl_safe_";
          };

          pruning.keep = [
            # Preserve other snapshots outside this job's prefix.
            {
              type = "regex";
              regex = "^zrepl_safe_";
              negate = true;
            }
            # Keep all snapshots for 2 hours, then thin progressively to ~5 years.
            {
              type = "grid";
              regex = "^zrepl_safe_";
              grid = "2x1h(keep=all) | 46x1h | 12x1d | 6x7d | 22x30d | 3x365d";
            }
          ];
        }
      ];
    };

    # Hosts supply the disks and vdev layout for rpool.
    disko.devices.zpool.rpool = {
      type = "zpool";
      options.ashift = "12";

      rootFsOptions = {
        mountpoint = "none";
        compression = "zstd";
        acltype = "posix";
        xattr = "sa";
        encryption = "aes-256-gcm";
        keyformat = "passphrase";
        keylocation = "file:///run/rpool.key";
      };

      postCreateHook = ''
        zfs set keylocation=prompt rpool
      '';

      # Datasets define storage policies, not application boundaries.
      # Only safe/* is snapshotted by zrepl. Use /run for runtime-only files.
      datasets =
        {
          # Roll back to @blank on every boot (rollback.nix).
          "local/root" = {
            type = "zfs_fs";
            mountpoint = "/";
            postCreateHook = ''
              zfs list -t snapshot rpool/local/root@blank >/dev/null 2>&1 ||
                zfs snapshot rpool/local/root@blank
            '';
          };

          # Nix garbage collection manages the store independently of root rollback.
          "local/nix" = {
            type = "zfs_fs";
            mountpoint = "/nix";
          };

          # Keep across reboots, but not required for recovery.
          "local/state" = {
            type = "zfs_fs";
            mountpoint = "/state";
          };

          # File-level preservation targets and /etc bind mounts.
          "safe/persist" = {
            type = "zfs_fs";
            mountpoint = "/persist";
          };

          # ZFS local-PV volumes backed by OpenEBS.
          "safe/persist/kubernetes" = {
            type = "zfs_fs";
            mountpoint = "none";
          };
        }
        // lib.mapAttrs'
          (
            path: mountpoint:
            lib.nameValuePair "safe/persist/${path}" {
              type = "zfs_fs";
              inherit mountpoint;
            }
          )
          {
            home = "/home";
            var-lib-nixos = "/var/lib/nixos";
            var-lib-openssh = "/var/lib/openssh";
            var-lib-sops-nix = "/var/lib/sops-nix";
            var-lib-rancher-k3s = "/var/lib/rancher/k3s";
          };
    };

    fileSystems."/persist".neededForBoot = true;
    fileSystems."/state".neededForBoot = true;
  };
}
