_: {
  flake.modules.nixos.networking =
    { lib, ... }:
    {
      options.networking.primaryIPv4Address = lib.mkOption {
        type = lib.types.str;
        description = "Primary IPv4 address for this system.";
      };

      config.networking = {
        useNetworkd = true;
        nftables.enable = true;
      };
    };
}
