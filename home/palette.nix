# Fleet colour scheme, as base16 hex without the `#`. A plain attrset rather
# than Stylix's config.lib.stylix.colors so the things that also run on hosts
# without Stylix (claude-code + pi on hannibal and lafayette, hermes as a
# system service) read the same values. Stylix takes it as base16Scheme.
#
# Gruvbox dark medium, from base16-schemes' gruvbox-dark-medium.yaml (dark hard
# and material dark medium were tried and dropped). Names that aren't
# palette-driven: LazyVim's colorscheme (neovim.nix), herdr's base theme,
# btop's hannibal fallback.
{
  base00 = "282828"; # bg
  base01 = "3c3836"; # panels
  base02 = "504945"; # selection
  base03 = "665c54"; # comments / bright black
  base04 = "bdae93";
  base05 = "d5c4a1"; # fg
  base06 = "ebdbb2";
  base07 = "fbf1c7";
  base08 = "fb4934"; # red
  base09 = "fe8019"; # orange
  base0A = "fabd2f"; # yellow
  base0B = "b8bb26"; # green
  base0C = "8ec07c"; # aqua
  base0D = "83a598"; # blue
  base0E = "d3869b"; # purple
  base0F = "d65d0e"; # brown
}
