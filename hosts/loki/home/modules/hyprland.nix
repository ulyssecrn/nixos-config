{ config, pkgs, ... }:

let
  # The desk ultrawide sits left of the laptop; any other external goes above.
  # Matched by EDID description, not port, so it doesn't depend on which
  # USB-C/HDMI it's plugged into.
  deskDesc = "Acer Technologies EDA343CUR J0 45360052B2X00";

  # Toggle mirroring with whatever external display is plugged in. eDP mirrors
  # the external (not the reverse) so the desktop is laid out at the external's
  # native resolution and eDP shows it scaled/letterboxed; the 16:10 panel only
  # exposes 2880x1800, so it can't take an ultrawide mode itself. State comes
  # from the live mirrorOf rather than a flag file so it self-corrects across
  # replug. The runtime rules outlive an unplug, so with no external this just
  # puts eDP back to native.
  mirror-toggle = pkgs.writeShellScript "mirror-toggle" ''
    mons=$(hyprctl monitors all -j)
    ext=$(echo "$mons" | ${pkgs.jq}/bin/jq -r '[.[] | select(.name != "eDP-1")][0].name // empty')
    ext_desc=$(echo "$mons" | ${pkgs.jq}/bin/jq -r '[.[] | select(.name != "eDP-1")][0].description // empty')
    edp_mirror=$(echo "$mons" | ${pkgs.jq}/bin/jq -r '.[] | select(.name == "eDP-1") | .mirrorOf')
    native='hl.monitor({ output = "eDP-1", mode = "highres", position = "0x0", scale = 1.5 })'

    if [ -z "$ext" ]; then
      hyprctl eval "$native"
      ${pkgs.libnotify}/bin/notify-send -r 5560 "Display" "No external display"
    elif [ "$edp_mirror" = none ]; then
      hyprctl eval "hl.monitor({ output = \"$ext\", mode = \"highres\", position = \"0x0\", scale = 1 })"
      hyprctl eval "hl.monitor({ output = \"eDP-1\", mode = \"highres\", position = \"0x0\", scale = 1.5, mirror = \"$ext\" })"
      ${pkgs.libnotify}/bin/notify-send -r 5560 "Display" "Mirroring $ext"
    else
      if [ "$ext_desc" = "${deskDesc}" ]; then pos=auto-left where="left of"; else pos=auto-center-up where="above"; fi
      hyprctl eval "$native"
      hyprctl eval "hl.monitor({ output = \"$ext\", mode = \"highres\", position = \"$pos\", scale = 1 })"
      ${pkgs.libnotify}/bin/notify-send -r 5560 "Display" "Extended — $ext $where laptop"
    fi
  '';

  # Backs waybar's coffee button. "awake" mutes every idle listener (what the
  # stock idle_inhibitor did); "display" still locks and blanks the screen but
  # skips the suspend. A runtime file rather than a wayland inhibitor because
  # hypridle has to tell the two modes apart.
  idle-mode = pkgs.writeShellScriptBin "idle-mode" ''
    state="$XDG_RUNTIME_DIR/idle-mode"
    mode=$(cat "$state" 2>/dev/null)
    case "$1" in
      toggle)
        if [ "$mode" = "$2" ]; then rm -f "$state"; else echo "$2" > "$state"; fi
        pkill -RTMIN+9 waybar
        ;;
      lock)
        [ "$mode" = awake ] || pidof hyprlock || hyprlock --grace 10
        ;;
      sleep)
        case "$mode" in
          awake) ;;
          display) hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })' ;;
          *) systemctl suspend ;;
        esac
        ;;
      *)
        case "$mode" in
          awake) echo '{"text":"󰅶 ","class":"awake","tooltip":"Staying awake"}' ;;
          display) echo '{"text":"󰅶 ","class":"display","tooltip":"Display sleeps, laptop stays awake"}' ;;
          *) echo '{"text":"󰾪 ","tooltip":"Left: stay awake · Right: display sleeps only"}' ;;
        esac
        ;;
    esac
  '';
in
{
  home.packages = [ idle-mode ];

  # ── Hypridle ──────────────────────────────────────────────────────────
  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
        ignore_dbus_inhibit = false;
      };

      listener = [
        {
          timeout = 60;
          # idle-mode keeps lock_cmd's pidof guard: a leaked hyprlock makes `pidof`
          # succeed and silently suppresses every later lock, including on lid close
          on-timeout = "idle-mode lock";
        }
        {
          timeout = 120;
          on-timeout = "idle-mode sleep";
          on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
        }
      ];
    };
  };

  # ── Hyprland ──────────────────────────────────────────────────────────
  wayland.windowManager.hyprland.settings = {
    config = {
      # ── Trackpad ──────────────────────────────────────────────────────
      input = {
        # EurKEY: plain US on every base key, accents behind right Alt
        # (AltGr+g é, +f è, +z à, +h ù, +c ç, +6 then a vowel for ^).
        kb_layout = "eu";
        touchpad = {
          natural_scroll = true;
          disable_while_typing = false;
          clickfinger_behavior = true;
          tap_to_click = false;
        };
      };
      xwayland = {
        force_zero_scaling = true;
      };
      # Auto-HDR flips eDP-1 into wide gamut when a fullscreen client asks for
      # HDR (YouTube in Brave), but the panel runs 8-bit XRGB8888, so Hyprland
      # errors "wide color gamut is enabled but the display is not in 10-bit mode".
      render.cm_auto_hdr = 0;
    };

    # ── Trackpoint ──────────────────────────────────────────────────────
    device = {
      name = "tpps/2-elan-trackpoint";
      sensitivity = -0.4;
    };
    gesture = [
      { fingers = 3; direction = "horizontal"; action = "workspace"; }
    ];

    # ── Monitors ────────────────────────────────────────────────────────
    monitor = [
      { output = "eDP-1"; mode = "highres"; position = "0x0"; scale = 1.5; }
      { output = "DP-1"; mode = "highres"; position = "auto-center-up"; scale = 1; }
      { output = "HDMI-A-1"; mode = "highres"; position = "auto-center-up"; scale = 1; }
      # Hyprland picks the last matching rule, so this must follow the port rules.
      { output = "desc:${deskDesc}"; mode = "highres"; position = "auto-left"; scale = 1; }
    ];
  };

  wayland.windowManager.hyprland.extraConfig = ''
    hl.bind("SUPER + M", hl.dsp.exec_cmd("${mirror-toggle}"))

    hl.on("hyprland.start", function()
      hl.exec_cmd("steam -silent")
    end)
  '';
}
