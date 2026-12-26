{ self, ... }:
{
  perSystem = { pkgs, ... }: {
    checks.zfs = pkgs.testers.runNixOSTest {
      imports = [ self.modules.nixosTest.zfs ];
    };
  };

  flake.modules.nixosTest.zfs = {
    name = "zfs";

    nodes.machine =
      { ... }:
      {
        imports = [
          self.modules.nixos.zfs
          self.modules.nixos.networking
          self.modules.nixos.preservation
          self.modules.nixos.init
        ];

        networking.hostId = "deadbeef";
        boot.supportedFilesystems = [ "zfs" ];

        virtualisation.emptyDiskImages = [ 4096 ];

        disko.devices.disk.test = {
          type = "disk";
          device = "/dev/vdb";
          content = {
            type = "gpt";
            partitions.zfs = {
              size = "100%";
              content = {
                type = "zfs";
                pool = "rpool";
              };
            };
          };
        };

        disko.enableConfig = false;
      };

    testScript =
      { nodes, ... }:
      let
        diskoScript = nodes.machine.system.build.diskoScript;
        pool = "rpool";
        root = "${pool}/local/root";
        nix = "${pool}/local/nix";
        state = "${pool}/local/state";
        persist = "${pool}/safe/persist";
        blankSnapshot = "${root}@blank";
      in
      ''
        machine.wait_for_unit("multi-user.target")

        machine.succeed("printf '%s' secretsecret > /run/rpool.key")
        machine.succeed("${diskoScript}")

        with subtest("datasets and properties"):
            machine.succeed("zpool status ${pool}")
            machine.succeed("zfs list ${root} ${nix} ${state} ${persist}")
            machine.succeed("zpool get -Ho value ashift ${pool} | grep -Fx 12")
            machine.succeed("zfs get -Ho value compression ${root} | grep -Fx zstd")
            machine.succeed("zfs get -Ho value acltype ${root} | grep -Fx posix")
            machine.succeed("zfs get -Ho value xattr ${root} | grep -Fx sa")

        with subtest("blank snapshot"):
            machine.succeed("zfs list -t snapshot -Ho name | grep -Fx ${blankSnapshot}")

        with subtest("postCreateHook"):
            machine.succeed("zfs get -Ho value keylocation ${pool} | grep -Fx prompt")

        with subtest("zrepl"):
            machine.succeed("systemctl is-active zrepl | grep -Fx active")
      '';
  };
}
