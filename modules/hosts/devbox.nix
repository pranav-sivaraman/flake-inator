{ self, inputs, ... }:
{
  flake.nixosConfigurations.devbox = inputs.nixpkgs.lib.nixosSystem {
    system = "aarch64-linux";

    modules = [
      inputs.microvm.nixosModules.microvm
      self.modules.nixos.home-manager
      self.modules.nixos.nix
      self.modules.nixos.system
      self.modules.nixos.openssh
      self.modules.nixos.psivaram

      (
        { config, lib, ... }:
        let
          user = self.lib.primaryUser;
          guestUid = 1000;
          guestGid = config.users.groups.users.gid;
        in
        {
          networking.hostName = "devbox";
          networking.useDHCP = true;
          networking.firewall.allowedTCPPorts = [ 22 ];

          # The store overlay is incompatible with automatic optimisation.
          nix.optimise.automatic = false;
          nix.settings.auto-optimise-store = false;

          # Guest GC can whiteout paths in the host's read-only store.
          nix.gc.automatic = false;

          security.sudo.wheelNeedsPassword = false;
          users.users.${user.name} = {
            uid = guestUid;
            # Keep the Rex user service (and its sessions) running at boot and
            # after logout.
            linger = true;
          };

          home-manager.users.${user.name} =
            { pkgs, ... }:
            let
              # The Rex release tarball has no top-level directory, so upstream
              # sets sourceRoot = ".". In Determinate's Native Linux Builder the
              # build root also holds builder.json and is owned by root, while
              # the build runs as nixbld, so unpackPhase's chmod on "." fails with
              # EPERM. Unpack into a subdirectory owned by the build user.
              rex = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex.overrideAttrs (_old: {
                sourceRoot = "rex-src";
                unpackPhase = ''
                  runHook preUnpack
                  mkdir -p rex-src
                  tar xf "$src" -C rex-src --mode=+w --warning=no-timestamp
                  runHook postUnpack
                '';
              });
            in
            {
              imports = [ inputs.rex.homeManagerModules.default ];

              # Installs the CLI and the fish completions from this package; the
              # Rex service defaults to it via programs.rex.package.
              programs.rex.package = rex;
              services.rex.enable = true;
            };

          microvm = {
            # TODO: Revisit the vfkit backend when microvm.nix can enforce
            # read-only virtiofs shares end-to-end. Currently vfkit hardcodes
            # readOnly=false (crc-org/vfkit#495) and the microvm.nix vfkit
            # runner ignores microvm.shares.*.readOnly. Also revisit once it
            # supports networking beyond user NAT.
            hypervisor = "qemu";
            vmHostPackages = inputs.nixpkgs.legacyPackages.aarch64-darwin;
            vcpu = 4;
            mem = 4096;

            # A single root disk keeps the Nix database and the writable
            # store overlay alongside the rest of the guest state.
            volumes = [
              {
                image = "root.img";
                mountPoint = "/";
                size = 65536;
                fsType = "ext4";
                autoCreate = true;
              }
            ];

            shares = [
              {
                tag = "ro-store";
                source = "/nix/store";
                mountPoint = "/nix/.ro-store";
                readOnly = true;
                proto = "9p";
              }
              {
                tag = "work";
                source = "${user.darwinHome}/work";
                mountPoint = "/mnt/host-work";
                readOnly = false;
                proto = "9p";
                securityModel = "none";
              }
            ];

            writableStoreOverlay = "/nix/.rw-store";

            interfaces = [
              {
                type = "user";
                id = "vm0";
                mac = "02:00:00:00:00:01";
              }
            ];

            forwardPorts = [
              {
                host.address = "127.0.0.1";
                host.port = 2222;
                guest.address = "10.0.2.15";
                guest.port = 22;
              }
            ];

            qemu.extraArgs = [
              "-monitor"
              "none"
            ];
          };

          programs.fuse.enable = true;
          boot.kernelModules = [ "fuse" ];

          # TODO: Benchmark bindfs overhead with real workloads. If it is
          # significant, keep build outputs and caches on the VM disk and
          # revisit a backend with native UID/GID translation (virtiofs on
          # Linux or vfkit once read-only sharing is supported).
          fileSystems."/work" = {
            device = "/mnt/host-work";
            fsType = "fuse.bindfs";
            depends = [ "/mnt/host-work" ];
            options = [
              "map=${toString user.darwinUid}/${toString guestUid}:@${toString user.darwinGid}/@${toString guestGid}"
              "allow_other"
            ];
          };

          # Avoid pulling documentation into the VM closure.
          documentation.enable = lib.mkDefault false;
        }
      )
    ];
  };
}
