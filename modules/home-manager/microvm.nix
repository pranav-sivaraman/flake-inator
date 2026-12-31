{ self, ... }:
{
  flake.modules.homeManager.microvm =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      runner = self.nixosConfigurations.devbox.config.microvm.declaredRunner;
      stateDir = "${config.xdg.stateHome}/microvm/devbox";
      workDir = "${config.home.homeDirectory}/work";
      logFile = "${stateDir}/console.log";

      launcher = pkgs.writeShellScript "microvm-devbox-launch" ''
        set -eu
        runner=${runner}/bin
        vm_pid=

        shutdown() {
          trap "" TERM INT
          if [ -n "$vm_pid" ]; then
            if [ -x "$runner/microvm-shutdown" ] && [ -S devbox.sock ]; then
              "$runner/microvm-shutdown" || true
            else
              kill -TERM "$vm_pid" 2>/dev/null || true
            fi
            wait "$vm_pid" 2>/dev/null || true
          fi
          exit 0
        }

        trap shutdown TERM INT
        "$runner/microvm-run" &
        vm_pid=$!
        wait "$vm_pid"
      '';
    in
    {
      programs.ssh.settings.devbox = {
        HostName = "127.0.0.1";
        Port = 2222;
        User = self.lib.primaryUser.name;
      };

      home.activation.microvmDevboxDirs = lib.hm.dag.entryBefore [ "setupLaunchAgents" ] ''
        run ${pkgs.coreutils}/bin/mkdir -p "${stateDir}" "${workDir}"
      '';

      launchd.agents.microvm-devbox = {
        enable = true;
        config = {
          ProgramArguments = [ "${launcher}" ];
          WorkingDirectory = stateDir;
          RunAtLoad = true;
          KeepAlive.SuccessfulExit = false;
          AbandonProcessGroup = true;
          ExitTimeOut = 60;
          StandardOutPath = logFile;
          StandardErrorPath = logFile;
          ThrottleInterval = 10;
        };
      };
    };
}
