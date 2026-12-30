{ self, ... }:
{
  flake.nixidyModules.recyclarr =
    { lib, ... }:
    let
      inherit (self.lib) security;
      inherit (self.lib.arrstack) namespace;

      # Recyclarr owns scores on these profiles. Inherit the guide's default
      # groups (including HDR on UHD) and drop stale scores when toggling groups.
      # https://recyclarr.dev/guide/cf-groups/
      profile = trash_id: {
        inherit trash_id;
        reset_unmatched_scores.enabled = true;
      };

      # In each UHD Import List, filter the HD source by the (UHD Sync) variant
      # and assign the local UHD profile. The two HD variants differ only by name.
      # https://trash-guides.info/Radarr/Tips/Sync-2-radarr-sonarr/#option-2-profiles
      hdProfiles = name: id: [
        (profile id // { inherit name; })
        (profile id // { name = "${name} (UHD Sync)"; })
      ];

      # LG 75SK8070AUB, Moonfin, Ethernet and TV speakers. Audio scores rank
      # releases, not tracks: keep all included audio, including lossless.
      # On BOTH UHD instances, comment out the DV-only rejection only when all
      # clients support Profile 5. Uncomment HDR10+ for a compatible TV/player.
      instances = {
        # https://trash-guides.info/Radarr/radarr-setup-quality-profiles/
        radarr.radarr = {
          base_url = "http://radarr:7878";
          api_key = "RADARR_API_KEY";
          quality_definition.type = "movie";
          quality_profiles = hdProfiles "HD Bluray + WEB" "d1d67249d3890e49bc12e275d989a7e9";
        };
        radarr.radarr-uhd = {
          base_url = "http://radarr-uhd:7878";
          api_key = "RADARR_UHD_API_KEY";
          quality_definition.type = "movie";
          quality_profiles = [
            # After testing disc bitrates on a faster player/network, swap these
            # lines. Reassign the Import List, Seerr and existing movies to the
            # new profile after sync, then retire the old profile in Radarr.
            (profile "64fb5f9858489bdac2af690e27c8f42f") # UHD Bluray + WEB
            # (profile "fd161a61e3ab826d3a22d53f935696dd") # Remux + WEB 2160p
          ];
          custom_format_groups.add = [
            { trash_id = "1616617ab3a14397a2b2321bcbda44d1"; } # DV Boost
            { trash_id = "7fc2751eef7e6bdc70b74136e5e35c76"; } # Reject DV without HDR fallback
            # { trash_id = "b29413a7487478fe98228ce79e5689e4"; } # HDR10+ Boost
            {
              trash_id = "47f0d69750de9e16855915fa73bb7b08"; # SDR
              select = [ "9c38ebb7384dada637be8899efa68e6f" ]; # Reject SDR, including WEB
            }
          ];
        };

        # https://trash-guides.info/Sonarr/sonarr-setup-quality-profiles/
        sonarr.sonarr = {
          base_url = "http://sonarr:8989";
          api_key = "SONARR_API_KEY";
          quality_definition.type = "series";
          quality_profiles = hdProfiles "WEB-1080p" "72dae194fc92bf828f32cde7744e51a1";
        };
        sonarr.sonarr-uhd = {
          base_url = "http://sonarr-uhd:8989";
          api_key = "SONARR_UHD_API_KEY";
          quality_definition.type = "series";
          quality_profiles = [ (profile "d1498e7d189fbe6c7110ceaabb7473e6") ]; # WEB-2160p
          custom_format_groups.add = [
            { trash_id = "e0b2774083df4265f25c9e5bc6c80940"; } # DV Boost
            { trash_id = "d776a1ea912a117d66d83b880ff2055d"; } # Reject DV without HDR fallback
            # { trash_id = "7d366c213e5c23a052b157356fac1921"; } # HDR10+ Boost
            {
              trash_id = "e1053c0ef622df3749fa43c22865663a"; # SDR
              select = [ "2016d1676f5ee13a5b7257ff86ac9a93" ]; # Reject SDR, including WEB
            }
          ];
        };
      };

      # toYAML quotes strings. Recyclarr needs an unquoted !env_var tag, not
      # a literal API key. Use the same names for the Kubernetes Secret fields.
      apiKeys = map (instance: instance.api_key) (lib.attrValues (instances.radarr // instances.sonarr));
      envTags = map (key: " !env_var ${key}") apiKeys;
      config = builtins.replaceStrings (map builtins.toJSON apiKeys) envTags (
        lib.generators.toYAML { } instances
      );
    in
    {
      applications.recyclarr = {
        inherit namespace;
        output.path = "apps/recyclarr";

        resources = {
          configMaps.recyclarr.data."recyclarr.yml" = config;

          # Preserve Recyclarr's resource IDs and guide checkout across one-shot runs.
          persistentVolumeClaims.recyclarr-config.spec = {
            storageClassName = "openebs-zfspv";
            accessModes = [ "ReadWriteOnce" ];
            resources.requests.storage = "1Gi";
          };

          cronJobs.recyclarr.spec = {
            schedule = "0 4 * * *";
            timeZone = "Etc/UTC";
            concurrencyPolicy = "Forbid";
            jobTemplate.spec = {
              backoffLimit = 1;
              activeDeadlineSeconds = 1800;
              template.spec = {
                automountServiceAccountToken = false;
                restartPolicy = "Never";
                securityContext = security.pod;
                containers = [
                  {
                    name = "recyclarr";
                    image = self.lib.imageRef "recyclarr";
                    securityContext = security.container;
                    args = [
                      "recyclarr"
                      "sync"
                      "--log"
                    ];
                    env = map (key: {
                      name = key;
                      valueFrom.secretKeyRef = {
                        name = "recyclarr-servarr-keys";
                        inherit key;
                      };
                    }) apiKeys;
                    volumeMounts = [
                      {
                        name = "config";
                        mountPath = "/config";
                      }
                      {
                        name = "profiles";
                        mountPath = "/config/recyclarr.yml";
                        subPath = "recyclarr.yml";
                        readOnly = true;
                      }
                    ];
                  }
                ];
                volumes = [
                  {
                    name = "config";
                    persistentVolumeClaim.claimName = "recyclarr-config";
                  }
                  {
                    name = "profiles";
                    configMap.name = "recyclarr";
                  }
                ];
              };
            };
          };
        };
      };
    };
}
