_: {
  flake.modules.nixos.networking = {
    networking = {
      useNetworkd = true;
      nftables.enable = true;
    };
  };
}
