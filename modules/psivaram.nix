{ self, ... }:
let
  sshKeys = [
    "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIBm/NvZHRsOINhjseCZ7aI2DbpaNPyZjw+eXPXpSRvlqAAAAEnNzaDphdXRoZW50aWNhdGlvbg=="
    "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIHiGaA36EZ/k/prPZpZwDN2e85UCTkmlCSmk1StomRqhAAAAEnNzaDphdXRoZW50aWNhdGlvbg=="
  ];
in
{
  flake.lib.primaryUser = {
    name = "psivaram";
    darwinHome = "/Users/psivaram";
    darwinUid = 501;
    darwinGid = 20;
    inherit sshKeys;
  };

  flake.modules.nixos.psivaram =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      sopsPresent = options ? sops.secrets;
      homeManagerPresent = options ? home-manager;
    in
    {
      config = lib.mkMerge [
        {
          users.users.psivaram = {
            isNormalUser = lib.mkDefault true;
            extraGroups = [ "wheel" ];
            description = "psivaram";
            openssh.authorizedKeys.keys = sshKeys;
          }
          // lib.optionalAttrs sopsPresent {
            hashedPasswordFile = config.sops.secrets."users/psivaram/hashedPassword".path;
          };

          users.users.root.openssh.authorizedKeys.keys = sshKeys;
          boot.initrd.network.ssh.authorizedKeys = sshKeys;
        }

        (lib.optionalAttrs sopsPresent {
          sops.secrets."users/psivaram/hashedPassword".neededForUsers = true;
        })

        (lib.optionalAttrs homeManagerPresent {
          home-manager.users.psivaram.imports = [
            self.modules.homeManager.default
          ];
        })
      ];
    };

  flake.modules.darwin.psivaram = {
    system.primaryUser = self.lib.primaryUser.name;
    users.users.${self.lib.primaryUser.name}.home = self.lib.primaryUser.darwinHome;
    home-manager.users.${self.lib.primaryUser.name}.imports = [
      self.modules.homeManager.default
    ];
  };
}
