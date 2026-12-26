{ inputs, self, ... }: {
  flake.modules.nixos.psivaram =
    { config, ... }:
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      sops.secrets."users/psivaram/hashedPassword".neededForUsers = true;

      users.users.psivaram = {
        isNormalUser = true;
        description = "psivaram";
        hashedPasswordFile = config.sops.secrets."users/psivaram/hashedPassword".path;
        openssh.authorizedKeys.keys = [
          "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIBm/NvZHRsOINhjseCZ7aI2DbpaNPyZjw+eXPXpSRvlqAAAAEnNzaDphdXRoZW50aWNhdGlvbg=="
          "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIHiGaA36EZ/k/prPZpZwDN2e85UCTkmlCSmk1StomRqhAAAAEnNzaDphdXRoZW50aWNhdGlvbg=="
        ];
      };

      home-manager.users.psivaram.imports = [ self.modules.homeManager.default ];
    };

  flake.modules.darwin.psivaram = {
    system.primaryUser = "psivaram";
    users.users.psivaram.home = "/Users/psivaram";
    home-manager.users.psivaram.imports = [ self.modules.homeManager.default ];
  };
}
