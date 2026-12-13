# niri, as a second session next to Hyprland (pick it with F3 in tuigreet).
# Noctalia (home/modules/noctalia.nix) is its bar, launcher, notifications,
# lock, idle and wallpaper, so none of the Hyprland-session daemons run here.
# Binds follow home/modules/hyprland.nix where niri has an equivalent.
{ config, lib, pkgs, ... }:

let
  c = config.lib.stylix.colors.withHashtag;
  noctalia = args: ''spawn "noctalia" "msg" ${lib.concatMapStringsSep " " (a: ''"${a}"'') args};'';

  workspaceBinds = lib.concatMapStrings (i: ''
    Mod+${i} { focus-workspace ${i}; }
    Mod+Shift+${i} { move-column-to-workspace ${i}; }
  '') (map toString (lib.range 1 8));

  desk = "Acer Technologies EDA343CUR J0 45360052B2X00";

  # niri can only auto-place a new output to the right, and has no output
  # hotplug event. A hotplug does fire WorkspacesChanged, so on that, centre
  # every external without a position in config.kdl above the laptop panel.
  # Two unpinned externals at once overlap, and niri then pushes one right.
  placeAbove = pkgs.writeShellApplication {
    name = "niri-place-above";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      place() {
        niri msg --json outputs | jq -r --arg desk "${desk}" '
          [.[] | select(.logical != null)] as $outs
          | ($outs[] | select(.name == "eDP-1") | .logical) as $l
          | $outs[]
          | select(.name != "eDP-1" and ([.make, .model, .serial // empty] | join(" ")) != $desk)
          | .logical as $o
          | [.name, $l.x + (($l.width - $o.width) / 2 | floor), $l.y - $o.height, $o.x, $o.y]
          | @tsv' |
        while IFS=$'\t' read -r name x y cx cy; do
          [[ $x == "$cx" && $y == "$cy" ]] || niri msg output "$name" position set -- "$x" "$y"
        done
      }
      place
      niri msg --json event-stream | while read -r event; do
        case $event in '{"WorkspacesChanged"'* | '{"ConfigLoaded"'*) place ;; esac
      done
    '';
  };
in
{
  home.packages = [ pkgs.xwayland-satellite ];  # niri spawns it on demand for X11 apps (Steam)

  # dunst/hypridle/hyprpaper hang off graphical-session.target, which niri
  # reaches too. Skipped, not failed, so nothing alerts. mkForce replaces the
  # modules' own "WAYLAND_DISPLAY", which this implies.
  systemd.user.services = lib.genAttrs [ "dunst" "hypridle" "hyprpaper" ] (_: {
    Unit.ConditionEnvironment = lib.mkForce "XDG_CURRENT_DESKTOP=Hyprland";
  });

  # Same file chooser as Hyprland. The gnome portal is what niri screencasts through.
  xdg.portal = {
    extraPortals = [ pkgs.xdg-desktop-portal-gnome pkgs.xdg-desktop-portal-gtk ];
    config.niri = {
      default = [ "gnome" "gtk" ];
      "org.freedesktop.impl.portal.FileChooser" = [ "kde" ];
    };
  };

  xdg.configFile."niri/config.kdl".text = ''
    input {
        keyboard {
            xkb { layout "eu"; }
            repeat-delay 300
            repeat-rate 75
        }
        touchpad {
            natural-scroll
            click-method "clickfinger"
        }
        trackpoint { accel-speed -0.4; }
        // 0% so hovering a half-visible column focuses it without scrolling
        // the strip under the pointer.
        focus-follows-mouse max-scroll-amount="0%"
        // Keyboard focus moves (other monitor, other column) bring the pointer
        // along, or the next twitch would focus back.
        warp-mouse-to-focus
    }

    output "eDP-1" {
        scale 1.5
        position x=0 y=0
    }
    // The desk ultrawide sits left of the laptop. Other externals go above it
    // (niri-place-above, below).
    output "${desk}" {
        scale 1
        position x=-3440 y=0
        // A half-width column is 1720px here; thirds fit three apps side by
        // side, and a lone window sits centred instead of hugging the left.
        layout {
            default-column-width { proportion 0.33333; }
            always-center-single-column
        }
    }

    layout {
        gaps 0
        default-column-width { proportion 0.5; }
        preset-column-widths {
            proportion 0.33333
            proportion 0.5
            proportion 0.66667
        }
        // Square, no gaps, same border colours as Hyprland.
        focus-ring { off; }
        border {
            width 2
            active-color "${c.base05}"
            inactive-color "${c.base03}"
        }
    }

    prefer-no-csd
    hotkey-overlay { skip-at-startup; }
    screenshot-path "~/Pictures/screenshots/screenshot_%Y-%m-%d_%H-%M-%S.png"

    environment {
        ELECTRON_OZONE_PLATFORM_HINT "wayland"
        QT_QPA_PLATFORM "wayland;xcb"
        GSK_RENDERER "ngl"
        SSH_AUTH_SOCK "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"
    }

    spawn-at-startup "noctalia"
    spawn-at-startup "${lib.getExe placeAbove}"
    spawn-at-startup "bitwarden"
    spawn-at-startup "nextcloud"
    spawn-at-startup "nm-applet"
    spawn-at-startup "localsend_app" "--hidden"
    spawn-at-startup "steam" "-silent"
    spawn-sh-at-startup "wpctl set-volume @DEFAULT_AUDIO_SINK@ 15%"

    // Noctalia's notification actions and window activation need this.
    debug { honor-xdg-activation-with-invalid-serial; }

    window-rule {
        match title="^Picture.in.[Pp]icture$"
        // Electron sets the title after the window opens, too late for
        // open-floating, and the app-id is lowercase.
        match app-id="^bitwarden$"
        match app-id="^brave-nngceckbapebfimnlniiiahkandclblb-Default$"
        match app-id="^(org.gnome.Calculator|gcr-prompter|nm-openconnect-auth-dialog|xdg-desktop-portal-gtk|Matplotlib|localsend_app|dev.noctalia.Noctalia)$"
        open-floating true
    }

    // Bitwarden reopens maximized when it was last closed maximized, and niri
    // takes a maximized window out of floating.
    window-rule {
        match app-id="^bitwarden$"
        open-maximized-to-edges false
    }

    layer-rule {
        match namespace="^noctalia-backdrop"
        place-within-backdrop true
    }

    binds {
        Mod+Shift+Slash { show-hotkey-overlay; }

        Mod+Return { spawn "kitty"; }
        Mod+B { spawn "brave"; }
        Mod+C { spawn "code"; }
        Mod+N { spawn "kitty" "nvim"; }
        Mod+F { spawn "dolphin"; }
        Mod+Space { ${noctalia [ "panel-toggle" "launcher" ]} }
        Mod+A { ${noctalia [ "panel-toggle" "control-center" ]} }
        Mod+Escape { ${noctalia [ "session" "lock" ]} }
        Mod+Shift+Q { ${noctalia [ "panel-toggle" "session" ]} }
        Mod+Shift+E { quit; }

        Mod+Q repeat=false { close-window; }
        Mod+Shift+F { toggle-window-floating; }
        Mod+Ctrl+F { switch-focus-between-floating-and-tiling; }
        Mod+M { maximize-column; }
        Mod+Ctrl+M { maximize-window-to-edges; }
        Mod+Shift+M { fullscreen-window; }
        Mod+R { switch-preset-column-width; }
        Mod+Minus { set-column-width "-10%"; }
        Mod+Equal { set-column-width "+10%"; }
        Mod+W { toggle-column-tabbed-display; }
        Mod+O repeat=false { toggle-overview; }
        Mod+Comma { consume-or-expel-window-left; }
        Mod+Period { consume-or-expel-window-right; }

        Mod+Left { focus-column-left; }
        Mod+Right { focus-column-right; }
        Mod+Up { focus-window-or-workspace-up; }
        Mod+Down { focus-window-or-workspace-down; }
        Mod+H { focus-column-left; }
        Mod+L { focus-column-right; }
        Mod+K { focus-window-or-workspace-up; }
        Mod+J { focus-window-or-workspace-down; }
        Mod+Shift+Left { move-column-left; }
        Mod+Shift+Right { move-column-right; }
        Mod+Shift+Up { move-window-up-or-to-workspace-up; }
        Mod+Shift+Down { move-window-down-or-to-workspace-down; }

        Mod+Ctrl+Up { focus-workspace-up; }
        Mod+Ctrl+Down { focus-workspace-down; }
        Mod+Ctrl+Left { focus-monitor-left; }
        Mod+Ctrl+Right { focus-monitor-right; }
        Mod+Shift+Ctrl+Left { move-column-to-monitor-left; }
        Mod+Shift+Ctrl+Right { move-column-to-monitor-right; }
        Mod+WheelScrollDown cooldown-ms=150 { focus-workspace-down; }
        Mod+WheelScrollUp cooldown-ms=150 { focus-workspace-up; }

    ${workspaceBinds}

        Mod+S { screenshot-screen; }
        Mod+Shift+S { screenshot-window; }
        Mod+Ctrl+S { screenshot; }

        XF86AudioRaiseVolume allow-when-locked=true { ${noctalia [ "volume-up" ]} }
        XF86AudioLowerVolume allow-when-locked=true { ${noctalia [ "volume-down" ]} }
        XF86AudioMute allow-when-locked=true { ${noctalia [ "volume-mute" ]} }
        XF86AudioMicMute allow-when-locked=true { ${noctalia [ "mic-mute" ]} }
        XF86MonBrightnessUp allow-when-locked=true { ${noctalia [ "brightness-up" ]} }
        XF86MonBrightnessDown allow-when-locked=true { ${noctalia [ "brightness-down" ]} }
        XF86AudioPlay allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "play-pause"; }
        XF86AudioNext allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "next"; }
        XF86AudioPrev allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "previous"; }
    }
  '';
}
