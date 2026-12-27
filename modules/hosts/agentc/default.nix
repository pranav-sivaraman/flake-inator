{ self, inputs, ... }:
{
  cluster = {
    apiHost = self.nixosConfigurations.agentc.config.networking.primaryIPv4Address;
    lanInterface = builtins.head (
      builtins.attrNames self.nixosConfigurations.agentc.config.networking.interfaces
    );
    sync = {
      url = "oci://ghcr.io/pranav-sivaraman/flake-inator-cluster";
      ref = "prod";
      path = "clusters/prod";
      pullSecret = "ghcr-auth";
    };
  };

  flake.nixosConfigurations.agentc = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      self.modules.nixos.default
      self.modules.nixos.k3s
      (
        { config, ... }:
        {
          networking.hostName = "agentc";
          networking.hostId = "abe40a67";

          hardware.facter.reportPath = ./facter.json;

          networking.primaryIPv4Address = "192.168.1.3";
          networking.interfaces.eno2 = {
            useDHCP = false;
            ipv4.addresses = [
              {
                address = config.networking.primaryIPv4Address;
                prefixLength = 24;
              }
            ];
          };
          networking.defaultGateway = {
            address = "192.168.1.1";
            interface = "eno2";
          };
          networking.nameservers = [ "192.168.1.1" ];

          services.k3s = {
            role = "server";
            nodeIP = config.networking.primaryIPv4Address;
          };

          disko.devices.disk.main = {
            type = "disk";
            device = "/dev/disk/by-id/nvme-WD_BLACK_SN850X_2000GB_253564800204";
            content = {
              type = "gpt";
              partitions = {
                ESP = {
                  size = "1G";
                  type = "EF00";
                  content = {
                    type = "filesystem";
                    format = "vfat";
                    mountpoint = "/boot";
                    mountOptions = [ "umask=0077" ];
                  };
                };
                zfs = {
                  size = "100%";
                  content = {
                    type = "zfs";
                    pool = "rpool";
                  };
                };
              };
            };
          };
        }
      )
    ];
  };
}
