{ den, lib, ... }:
let
  inherit (lib) mkOption types;
  toLua = lib.generators.toLua { multiline = false; };
in
{
  den.aspects.desktop.hyprland = {
    settings.eco = {
      disableShadows = mkOption {
        type = types.bool;
        default = false;
        description = "Disable window drop shadows in eco mode.";
      };

      disableAnimations = mkOption {
        type = types.bool;
        default = false;
        description = "Disable Hyprland animations in eco mode.";
      };
    };

    homeManager =
      {
        config,
        host,
        pkgs,
        ...
      }:
      let
        isLaptop = host.hasAspect den.aspects.hardware.laptop;
        hasNoctalia = host.hasAspect den.aspects.desktop.noctalia;
        cfg = host.settings.desktop.hyprland.eco;

        baseDecoration = config.wayland.windowManager.hyprland.settings.config.decoration or { };
        baseBlur = baseDecoration.blur or { };
        baseShadow = baseDecoration.shadow or { };
        dimNormal = lib.boolToString (baseDecoration.dim_inactive or true);

        blurNormal = toLua (baseBlur // { enabled = true; });

        shadowEco = lib.optionalString cfg.disableShadows ", shadow = { enabled = false }";
        shadowNormal = lib.optionalString cfg.disableShadows ", shadow = ${
          toLua (baseShadow // { enabled = true; })
        }";

        animEco = lib.optionalString cfg.disableAnimations ", animations = { enabled = false }";
        animNormal = lib.optionalString cfg.disableAnimations ", animations = { enabled = true }";

        hyprEco = pkgs.writeShellApplication {
          name = "hypr-eco";
          runtimeInputs = with pkgs; [
            coreutils
            gnugrep
            hyprland
            systemd
          ];
          text = ''
            set -euo pipefail

            # Bail cleanly if invoked outside a live Hyprland session
            [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || exit 0

            apply_eco() {
              hyprctl eval 'hl.config({ decoration = { dim_inactive = false, blur = { enabled = false }${shadowEco} }${animEco} })' >/dev/null
            }

            apply_normal() {
              hyprctl eval 'hl.config({ decoration = { dim_inactive = ${dimNormal}, blur = ${blurNormal}${shadowNormal} }${animNormal} })' >/dev/null
            }

            detect_profile() {
              if [ -n "''${NOCTALIA_POWER_PROFILE:-}" ]; then
                printf '%s\n' "$NOCTALIA_POWER_PROFILE"
                return
              fi

              if profile=$(busctl get-property net.hadess.PowerProfiles \
                /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null); then
                profile="''${profile#s \"}"
                profile="''${profile%\"}"
                printf '%s\n' "$profile"
                return
              fi

              for ps in /sys/class/power_supply/*; do
                if [ -r "$ps/type" ] && [ "$(cat "$ps/type")" = "Mains" ] && [ -r "$ps/online" ]; then
                  if [ "$(cat "$ps/online")" = "0" ]; then
                    printf 'power-saver\n'
                  else
                    printf 'performance\n'
                  fi
                  return
                fi
              done

              printf 'balanced\n'
            }

            mode="''${1:-auto}"
            case "$mode" in
              on|eco)
                apply_eco
                ;;
              off|normal)
                apply_normal
                ;;
              toggle)
                if hyprctl repl 'hl.get_config("decoration.blur.enabled")' | grep -qw 'false'; then
                  apply_normal
                else
                  apply_eco
                fi
                ;;
              auto)
                if [ "$(detect_profile)" = "power-saver" ]; then
                  apply_eco
                else
                  apply_normal
                fi
                ;;
              *)
                echo "Usage: hypr-eco [on|off|toggle|auto]" >&2
                exit 2
                ;;
            esac
          '';
        };
      in
      lib.mkIf isLaptop (
        {
          home.packages = [ hyprEco ];
        }
        // lib.optionalAttrs hasNoctalia {
          programs.noctalia.settings.hooks = {
            started = [ "${hyprEco}/bin/hypr-eco auto" ];
            power_profile_changed = [ "${hyprEco}/bin/hypr-eco auto" ];
          };
        }
      );
  };
}
