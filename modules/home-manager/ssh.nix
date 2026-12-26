{
  flake.modules.homeManager.ssh =
    { lib, pkgs, ... }:
    let
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;

      ssh-askpass-mac = pkgs.writeShellScriptBin "ssh-askpass" ''
        exec /usr/bin/osascript - "$@" <<'APPLESCRIPT'
        on run argv
          set message to argv as text
          set prompt to system attribute "SSH_ASKPASS_PROMPT"

          if prompt is "none" then
            display dialog message buttons {"OK"} default button "OK" with title "SSH authentication"
          else if prompt is "confirm" then
            display dialog message buttons {"No", "Yes"} default button "Yes" cancel button "No" with title "SSH authentication"
          else
            display dialog message default answer "" with hidden answer with title "SSH authentication"
            return text returned of result
          end if
        end run
        APPLESCRIPT
      '';
    in
    {
      home.packages = lib.optionals isDarwin [ ssh-askpass-mac ];

      programs.ssh = {
        enable = true;
        package = lib.mkIf isDarwin pkgs.openssh;
        enableDefaultConfig = false;
        settings = {
          "github.com" = {
            User = "git";
          };
          "*" = {
            Compression = true;
            ControlMaster = "auto";
            ControlPath = "/tmp/%r@%h:%p";
            ControlPersist = "yes";
            ForwardAgent = true;
            ServerAliveCountMax = 15;
            ServerAliveInterval = 15;
            SetEnv = {
              TERM = "xterm-256color";
            };
          };
        };
      };

      services.ssh-agent = {
        enable = true;
      };

      launchd.agents.ssh-agent.config.EnvironmentVariables = lib.mkIf isDarwin {
        SSH_ASKPASS = "${ssh-askpass-mac}/bin/ssh-askpass";
        SSH_ASKPASS_REQUIRE = "prefer";
        DISPLAY = ":0";
      };
    };
}
