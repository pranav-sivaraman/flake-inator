{ inputs, ... }:
{
  flake.modules.nixos.systemd =
    { lib, pkgs, ... }:
    {
      # Let bootctl verify the pre-provisioned entry token on read-only /etc.
      # Override only the NixOS package to avoid rebuilding systemd's dependents.
      systemd.package = lib.mkIf (lib.versionOlder pkgs.systemd.version "262.3") (
        pkgs.systemd.overrideAttrs (old: {
          patches = old.patches ++ [ inputs.systemd-entry-token-fix.outPath ];
        })
      );
    };
}
