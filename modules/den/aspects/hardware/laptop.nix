{ lib, ... }:
let
  inherit (lib) mkOption types;
in
{
  den.aspects.hardware.laptop = {
    settings = {
      profileOnAc = mkOption {
        type = types.enum [
          "PRF"
          "BAL"
          "SAV"
        ];
        default = "PRF";
        description = "Automatic TLP profile on AC power.";
      };

      profileOnBat = mkOption {
        type = types.enum [
          "PRF"
          "BAL"
          "SAV"
        ];
        default = "SAV";
        description = "Automatic TLP profile on battery power.";
      };

      usbAutosuspend = mkOption {
        type = types.bool;
        default = false;
        description = "Enable TLP USB autosuspend.";
      };

      extraSettings = mkOption {
        type = types.attrsOf types.anything;
        default = { };
        description = "Host-specific TLP settings merged over the shared laptop defaults.";
      };
    };

    persist = {
      directories = [
        "/var/lib/upower"

        # Preserve Powertop calibration parameters across /cache wipes
        {
          directory = "/var/cache/powertop";
          mode = "0700";
        }
      ];
    };

    nixos =
      { host, pkgs, ... }:
      let
        cfg = host.settings.hardware.laptop;
      in
      {
        environment.systemPackages = with pkgs; [
          brightnessctl
          powertop
        ];

        services = {
          logind.settings.Login = {
            HandleLidSwitch = "suspend";
            HandleLidSwitchExternalPower = "ignore";
            HandleLidSwitchDocked = "ignore";
            HandlePowerKey = "suspend";
            HandleSuspendKey = "suspend";
            HandleHibernateKey = "suspend";
            PowerKeyIgnoreInhibited = "yes";
            SuspendKeyIgnoreInhibited = "yes";
            HibernateKeyIgnoreInhibited = "yes";
          };

          # tlp-pd implements the power-profiles-daemon D-Bus API
          power-profiles-daemon.enable = lib.mkForce false;
          upower.enable = true;

          tlp = {
            enable = true;
            pd.enable = true;
            settings = {
              TLP_PROFILE_AC = cfg.profileOnAc;
              TLP_PROFILE_BAT = cfg.profileOnBat;

              # (_ON_AC/_ON_BAT work on TLP 1.10 and auto-translate to _ON_PRF/_ON_BAL on 1.11)
              CPU_BOOST_ON_AC = 1;
              CPU_BOOST_ON_BAT = 1;
              CPU_BOOST_ON_SAV = 0;
              CPU_HWP_DYN_BOOST_ON_AC = 1;
              CPU_HWP_DYN_BOOST_ON_BAT = 1;
              CPU_HWP_DYN_BOOST_ON_SAV = 0;

              USB_AUTOSUSPEND = if cfg.usbAutosuspend then 1 else 0;
            }
            // cfg.extraSettings;
          };

          scx-loader = {
            enable = true;
            config = {
              default_sched = "scx_lavd";
              default_mode = "Auto";

              scheds.scx_lavd = {
                autoMode = [ "--autopower" ];
                gamingMode = [ "--performance" ];
                lowLatencyMode = [ "--performance" ];
                powersaveMode = [ "--powersave" ];
                serverMode = [ "--performance" ];
              };
            };
          };
        };
      };
  };
}
