{
  self,
  inputs,
  config,
  ...
}:
let
  inherit (config.cluster) apiHost;
in
{
  flake.nixosConfigurations.agentn = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      self.modules.nixos.default
      self.modules.nixos.k3s
      self.modules.nixos.k3s-democratic-csi-server
      (
        { config, ... }:
        {
          networking.hostName = "agentn";
          networking.hostId = "7f4b3e92";

          hardware.facter.reportPath = ./facter.json;

          networking.primaryIPv4Address = "192.168.1.2";
          networking.interfaces.enp2s0 = {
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
            interface = "enp2s0";
          };
          networking.nameservers = [ "192.168.1.1" ];

          services.k3s = {
            role = "agent";
            serverAddr = "https://${apiHost}:6443";
            nodeIP = config.networking.primaryIPv4Address;
          };

          disko.devices = {
            disk =
              let
                mkDataDisk = device: {
                  type = "disk";
                  inherit device;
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
              in
              {
                boot = {
                  type = "disk";
                  device = "/dev/disk/by-id/mmc-DV4064_0x03086a32";
                  content = {
                    type = "gpt";
                    partitions.ESP = {
                      size = "1G";
                      type = "EF00";
                      content = {
                        type = "filesystem";
                        format = "vfat";
                        mountpoint = "/boot";
                        mountOptions = [
                          "nofail"
                          "umask=0077"
                        ];
                      };
                    };
                  };
                };
                data1 = mkDataDisk "/dev/disk/by-id/nvme-Samsung_SSD_990_EVO_Plus_4TB_S7U8NJ0Y405006Z";
                data2 = mkDataDisk "/dev/disk/by-id/nvme-Samsung_SSD_990_EVO_Plus_4TB_S7U8NJ0Y514985X";
                data3 = mkDataDisk "/dev/disk/by-id/nvme-WD_BLACK_SN7100_4TB_25203H800223";
              };

            zpool.rpool.mode.topology = {
              type = "topology";
              vdev = [
                {
                  mode = "raidz1";
                  members = [
                    "data1"
                    "data2"
                    "data3"
                  ];
                }
              ];
            };
          };
        }
      )
    ];
  };
}
