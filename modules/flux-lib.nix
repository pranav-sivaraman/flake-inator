{ lib, ... }:
let
  mkOCIChart = chart: {
    kind = "OCIRepository";
    spec = {
      url = "${lib.removeSuffix "/" chart.repo}/${chart.chart}";
      ref.tag = chart.version;
    };
  };
in
{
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
        chart = mkOCIChart chart;
      }
      // spec;
    };
}
