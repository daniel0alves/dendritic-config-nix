{ den, lib, ... }:
let
  inherit (lib) mkOption types;
in
{
  den.aspects.hardware.cpu.intel = {
    settings = {
      maxPerf = {
        enable = mkOption {
          type = types.bool;
          default = true;
          description = "Cap intel_pstate max performance percentage per TLP profile on Intel laptops.";
        };

        performance = mkOption {
          type = types.ints.between 0 100;
          default = 100;
          description = "CPU_MAX_PERF percentage for the performance (AC) TLP profile.";
        };

        balanced = mkOption {
          type = types.ints.between 0 100;
          default = 80;
          description = "CPU_MAX_PERF percentage for the balanced (BAT) TLP profile.";
        };

        powerSaver = mkOption {
          type = types.ints.between 0 100;
          default = 60;
          description = "CPU_MAX_PERF percentage for the power-saver (SAV) TLP profile.";
        };
      };

      lpmd = {
        enable = mkOption {
          type = types.bool;
          default = true;
          description = "Enable Intel Low Power Mode Daemon (intel-lpmd) on Intel laptops (active on hybrid CPUs like Alder Lake+; exits cleanly on older non-hybrid CPUs).";
        };

        configOverrides = mkOption {
          type = types.attrsOf (types.either types.int types.str);
          default = {
            BalancedDef = 0;
            PowersaverDef = 0;
          };
          description = "Top-level XML overrides applied to shipped intel_lpmd platform configs (0 = opportunistic auto, 1 = force on, -1 = force off).";
        };
      };
    };

    nixos =
      { host, ... }:
      let
        cfg = host.settings.hardware.cpu.intel;
        isLaptop = host.hasAspect den.aspects.hardware.laptop;
      in
      {
        hardware.cpu.intel.updateMicrocode = true;
        boot.kernelModules = [ "kvm-intel" ];
        boot.kernelParams = [
          "intel_iommu=on"
          "iommu=pt"
        ];

        services = {
          thermald.enable = true;

          intel-lpmd = lib.mkIf (isLaptop && cfg.lpmd.enable) {
            enable = true;
            inherit (cfg.lpmd) configOverrides;
          };

          tlp.settings = lib.mkIf (isLaptop && cfg.maxPerf.enable) {
            CPU_MAX_PERF_ON_AC = lib.mkDefault cfg.maxPerf.performance;
            CPU_MAX_PERF_ON_BAT = lib.mkDefault cfg.maxPerf.balanced;
            CPU_MAX_PERF_ON_SAV = lib.mkDefault cfg.maxPerf.powerSaver;
          };
        };
      };
  };
}
