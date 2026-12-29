{ lib, ... }:
let
  mkOCIChart = chart: {
    kind = "OCIRepository";
    spec = {
      url = "${lib.removeSuffix "/" chart.repo}/${chart.chart}";
      ref.tag = chart.version;
    };
  };

  mkHTTPChart = chart: {
    kind = "HelmChart";
    spec = {
      inherit (chart) chart version;
      interval = lib.mkDefault "1h";
      sourceRef = {
        kind = "HelmRepository";
        name = chart.chart;
      };
    };
  };
in
{
  # TODO: Share hash-pinned chart artifacts between Flux and offline VM tests.
  # It currently fetches by version without checking Nix's chartHash.
  flake.lib.mkHelmRelease =
    {
      chart,
      namespace,
      spec ? { },
    }:
    {
      metadata.namespace = namespace;
      spec = {
        interval = lib.mkDefault "1h";
        chart = if lib.hasPrefix "oci://" chart.repo then mkOCIChart chart else mkHTTPChart chart;
      }
      // spec;
    };

  flake.lib.mkHTTPRepository =
    { chart, namespace }:
    {
      helmRepositories.${chart.chart} = {
        metadata.namespace = namespace;
        spec = {
          interval = lib.mkDefault "1h";
          url = chart.repo;
        };
      };
    };
}
