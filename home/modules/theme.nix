# Desktop-only Stylix layer: GUI targets, fonts, wallpaper, cursor and the KDE
# kdeglobals shim. The palette + TUI core lives in home/modules/stylix.nix
# (imported fleet-wide via home/profiles/base.nix); this module only adds the
# bits that need a graphical session, so it's imported only from desktop.nix.
{ config, lib, pkgs, inputs, ... }:

let
  c = config.lib.stylix.colors;
  renderQt = template: extension:
    c { template = builtins.readFile "${inputs.stylix}/modules/qt/${template}"; inherit extension; };

  # Stylix's Kvantum theme, re-rendered from its own templates and patched:
  # - alternate rows used the panel colour, striping every list;
  # - selected items were filled light beige (base04) and the highlight was
  #   pink, while widgets disagree on whether selected text is light or dark
  #   (Dolphin's Places sidebar draws its own). Selection is now the usual
  #   Gruvbox grey (base02) with light text everywhere.
  kvantumPatched = pkgs.runCommandLocal "base16-kvantum-patched" { nativeBuildInputs = [ pkgs.perl ]; } ''
    d=$out/share/Kvantum/Base16KvantumPatched
    mkdir -p $d
    perl -0pe 's{(<g[^>]*id="itemview-(?:toggled|pressed)-[a-z]+"[^>]*>.*?</g>|<[^<>]*id="itemview-(?:toggled|pressed)(?:-[a-z]+)?"[^<>]*>)}{(my $x = $1) =~ s/#${c.base04}/#${c.base02}/gi; $x}gse' \
      ${renderQt "kvantum.svg.mustache" ".svg"} > $d/Base16KvantumPatched.svg
    sed -e 's/^alt\.base\.color=.*/alt.base.color=#${c.base00}/' \
        -e 's/^highlight\.color=.*/highlight.color=#${c.base02}/' \
        -e 's/^highlight\.text\.color=.*/highlight.text.color=#${c.base05}/' \
        ${renderQt "kvconfig.mustache" ".kvconfig"} > $d/Base16KvantumPatched.kvconfig
  '';
in
{
  qt.kvantum = {
    themes = [ kvantumPatched ];
    settings.General.theme = lib.mkForce "Base16KvantumPatched";
  };

  stylix = {
    image = ../../wallpapers/brooklyn-bridge.jpg;

    cursor = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Ice";
      size = 24;
    };

    # Without an icon theme, Qt/KDE apps fell back to dark built-in icons on a
    # dark background (Dolphin's toolbar). Stylix writes it into GTK and
    # qt6ct; kdeglobals below covers KDE apps, rofi.nix reads it too.
    icons = {
      enable = true;
      package = pkgs.gruvbox-plus-icons;
      dark = "Gruvbox-Plus-Dark";
      light = "Gruvbox-Plus-Light";
    };
  };

  home.pointerCursor.enable = true;

  stylix = {

    fonts = {
      monospace = { package = pkgs.nerd-fonts.jetbrains-mono; name = "JetBrainsMono Nerd Font"; };
      sansSerif = { package = pkgs.noto-fonts; name = "Noto Sans"; };
      serif     = { package = pkgs.noto-fonts; name = "Noto Serif"; };
      emoji     = { package = pkgs.noto-fonts-color-emoji; name = "Noto Color Emoji"; };
      # GTK/Qt app text (KiCad, Dolphin, dialogs); Stylix defaults it to 12.
      sizes.applications = 10;
      sizes.terminal = 10;
    };

    targets = {
      kitty.enable = true;
      ghostty.enable = true;
      gtk = {
        enable = true;
        # adw-gtk3 rounds message dialogs (save/discard prompts); square them
        # like every other window under niri.
        extraCss = ''
          messagedialog.csd.background, messagedialog .titlebar, messagedialog.csd decoration {
            border-radius: 0;
          }
        '';
      };
      qt.enable = true;
      dunst.enable = true;
      vscode.enable = true;            # generates the "Stylix" colour theme + fonts
      # Stylix owns the wallpaper — drives services.hyprpaper from stylix.image.
      hyprpaper.enable = true;
      # Stylix owns fonts — installs the font packages and writes
      # fonts.fontconfig.defaultFonts (at mkOrder priority, still overridable).
      font-packages.enable = true;
      fontconfig.enable = true;
      # Stage 2 — these keep custom layouts, colours interpolated by hand.
      waybar.enable = false;
      rofi.enable = false;
      hyprlock.enable = false;
    };
  };

  gtk.enable = true;
  # Stylix always picks the light adw-gtk3. Its named colours get recoloured,
  # but it hardcodes near-black text in places (message dialog buttons), which
  # is unreadable on a dark palette. The dark variant hardcodes white there.
  gtk.theme.name = lib.mkForce "adw-gtk3-dark";

  # KDE-framework apps (Dolphin, Okular, Gwenview…) run on Hyprland without
  # Plasma, so they read kdeglobals. Themed via Kvantum (Stylix's
  # Base16Kvantum). Non-obvious bits:
  #   widgetStyle=kvantum             — use the Kvantum theme for widgets
  #   [UiSettings] ColorScheme=*      — defer to Kvantum's colours, not a default scheme
  #   [Colors:View] BackgroundNormal=#00000000 — transparent item-view bg so
  #     file lists show Kvantum's dark background instead of defaulting to white
  xdg.configFile."kdeglobals".text = ''
    [General]
    TerminalApplication=kitty

    [Colors:View]
    BackgroundNormal=#00000000

    [Icons]
    Theme=${config.stylix.icons.dark}

    [KDE]
    widgetStyle=kvantum

    [UiSettings]
    ColorScheme=*
  '';
}
