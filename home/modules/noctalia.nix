# Noctalia v5, the shell for the niri session (spawned from home/modules/niri.nix,
# so it never runs under Hyprland). Settings changed in its GUI land in
# ~/.local/state/noctalia/settings.toml and win over these; delete that file to
# fall back to what's declared here.
{ config, lib, pkgs, ... }:

let
  p = lib.mapAttrs (_: hex: "#${hex}") (import ../palette.nix);

  # Time + date above the password box. Placement is in the output's logical
  # size; box size scales the text. This only seeds the layout: Noctalia copies
  # it into the state settings.toml (adding a login box per connector it sees),
  # and that copy wins. Move things with `noctalia msg lockscreen-widgets-edit`,
  # or drop [lockscreen_widgets] from the state file to re-seed from here.
  lockWidgets = { id, output, w, h, clock, date, color ? null }:
    let
      at = { cx, cy }: box_width: box_height: {
        inherit output cx cy box_width box_height;
        placement_width = w;
        placement_height = h;
      };
      text = format: { inherit format; center_text = true; background = false; shadow = false; }
        // lib.optionalAttrs (color != null) { inherit color; };
    in {
      "lockscreen-clock@${id}" = at clock 560.0 200.0 // { type = "clock"; settings = text "{:%H:%M}"; };
      "lockscreen-date@${id}" = at date 560.0 60.0 // { type = "clock"; settings = text "{:%A %d %B}"; };
      "lockscreen-login-box@${id}" = at { cx = w / 2; cy = h - 182; } 810.0 196.0 // { type = "login_box"; };
    };

  lockOutputs = [
    {
      id = "eDP-1"; output = "eDP-1"; w = 1920.0; h = 1200.0;
      clock = { cx = 1432.0; cy = 188.0; };
      date = { cx = 1432.0; cy = 288.0; };
      color = "primary_container";
    }
    {
      id = "desk"; output = "Acer Technologies EDA343CUR J0 45360052B2X00"; w = 3440.0; h = 1440.0;
      clock = { cx = 1720.0; cy = 432.0; };
      date = { cx = 1720.0; cy = 572.0; };
    }
  ];
  lockLayout = lib.mergeAttrsList (map lockWidgets lockOutputs);
in
{
  # The tailscale plugin slims `tailscale status --json` with jq before parsing.
  home.packages = [ pkgs.jq ];

  programs.noctalia = {
    enable = true;
    # Upstream defaults to the `login` service, whose pam_fprintd fights
    # Noctalia for the reader: a password unlock hangs ~1 min on its timeouts.
    # `noctalia` is password-only (system/profiles/desktop.nix).
    package = pkgs.noctalia.overrideAttrs (old: {
      mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dpam_service=noctalia" ];
      # The override misses Hydra's cache, so the suite runs on genghis, where
      # its timing tests fail under a loaded flake-bot build (2026-12-24).
      # Hydra runs them on the unmodified package.
      doCheck = false;
    });

    customPalettes.fleet = {
      version = 2;
      dark = {
        primary = p.base0D;
        on_primary = p.base00;
        secondary = p.base0E;
        on_secondary = p.base00;
        tertiary = p.base0C;
        on_tertiary = p.base00;
        error = p.base08;
        on_error = p.base00;
        surface = p.base00;
        on_surface = p.base05;
        on_surface_variant = p.base04;
        surface_container = p.base01;
        outline_variant = p.base03;
        shadow = "#000000";
        hover = p.base02;
        on_hover = p.base05;
        terminal = rec {
          background = p.base00;
          foreground = p.base05;
          cursor = p.base05;
          cursor_text = p.base00;
          selection_bg = p.base02;
          selection_fg = p.base05;
          normal = {
            black = p.base01;
            red = p.base08;
            green = p.base0B;
            yellow = p.base0A;
            blue = p.base0D;
            magenta = p.base0E;
            cyan = p.base0C;
            white = p.base05;
          };
          bright = normal // { black = p.base03; white = p.base07; };
        };
      };
    };

    settings = {
      theme = {
        mode = "dark";
        source = "custom";
        custom_palette = "fleet";
        # Stylix themes the apps. Noctalia's templates would write into the same
        # configs, which are read-only store links here anyway.
        templates.enable_builtin_templates = false;
        sync_color_scheme = false;
      };

      wallpaper.default.path = "${config.stylix.image}";

      # Off by default, and nothing else answers polkit prompts under niri.
      shell.polkit_agent = true;

      # First "Battery low" notification at 20% (default 10). The 5% and 2%
      # critical ones are fixed.
      battery.warning_threshold = 20;

      # In-repo plugin instead of the community tailscale one: its widget
      # renders glyph + peer counts, not the old waybar "VPN <exit node>" look.
      # A path source, so plugin edits apply on a noctalia restart, no rebuild.
      plugins = {
        enabled = [ "ucorne/tailscale" ];
        source = [
          {
            name = "ucorne";
            kind = "path";
            location = "${config.home.homeDirectory}/.nixos/home/modules/noctalia-plugins";
            enabled = true;
          }
        ];
      };

      # Full width, flush with the top edge, laid out like the old waybar:
      # coloured text labels, plain values, no icons. Noctalia has no format
      # strings and colours a widget's label and value alike, so each label is
      # its own static `text` widget in front of a glyph-less value widget.
      bar.default = {
        margin_ends = 0;
        radius = 0;
        radius_top_left = 0;
        radius_top_right = 0;
        radius_bottom_left = 0;
        radius_bottom_right = 0;
        # waybar was bold 9pt on a ~24px bar.
        font_family = config.stylix.fonts.monospace.name;
        font_weight = 700;
        font_scale = 0.85;
        thickness = 28;
        widget_spacing = 8;
        # Off: with square full-width ends they drew a stray corner shadow.
        shadow = false;
        concave_edge_corners = false;
        start = [ "workspaces" "sep" "cpu-label" "cpu" "ram-label" "ram" "temp-label" "temp" "net-label" "network_rx" "network_tx" ];
        center = [ "active_window" ];
        end = [ "tray" "notifications" "caffeine" "sep" "vol-label" "volume" "bat-label" "battery" "tailscale" "wifi-label" "network" "sep" "clock" "control-center" ];
      };
      widget = let
        label = text: color: { type = "text"; inherit text color; interactive = false; };
        value = attrs: { show_glyph = false; color = p.base05; } // attrs;
        sysmon = stat: value { type = "sysmon"; inherit stat; visualization = "none"; };
      in {
        sep = label "|" p.base03;
        cpu-label = label "CPU" p.base0C;
        ram-label = label "MEM" p.base0E;
        temp-label = label "TEMP" p.base0B;
        net-label = label "NET" p.base0A;
        vol-label = label "VOL" p.base0C;
        bat-label = label "BAT" p.base0E;
        wifi-label = label "WIFI" p.base0A;

        cpu = sysmon "cpu_usage";
        ram = sysmon "ram_pct";
        temp = sysmon "cpu_temp";
        network_rx = sysmon "net_rx" // { custom_label = "↓"; };
        network_tx = sysmon "net_tx" // { custom_label = "↑"; };
        volume = value { };
        # No text-only way to show charging: the glyph after the percentage
        # turns into a battery with a bolt while charging.
        battery = value { show_glyph = true; glyph_position = "after"; };
        network = value { };
        # Exit-node status like the old waybar module; click opens the picker.
        tailscale = { type = "ucorne/tailscale:vpn"; };
        clock = {
          format = "{:%H:%M:%S  %d-%m-%Y}";
          tooltip_format = "{:%A %d %B %Y}";
          actions.left = "panel-toggle session";
        };
      };

      lockscreen_widgets = {
        enabled = true;
        schema_version = 2;
        widget_order = lib.attrNames lockLayout;
        widget = lockLayout;
      };

      # Same timings as hypridle on loki: lock at 1 min, suspend at 2.
      # Suspend locks first (lock_before_suspend defaults to true).
      idle.behavior = {
        lock = { action = "lock"; timeout = 60; enabled = true; };
        screen-off.enabled = false;
        suspend = { action = "suspend"; timeout = 120; enabled = true; };
      };
    };
  };
}
