# Standalone lazygit, coloured from the fleet palette to match the one inside
# Neovim (snacks layers its own theme over this file there, see neovim.nix).
{ ... }:

let
  p = builtins.mapAttrs (_: hex: "#${hex}") (import ../palette.nix);
in
{
  programs.lazygit = {
    enable = true;
    settings = {
      os.editPreset = "nvim";
      gui = {
        nerdFontsVersion = "3";
        theme = {
          activeBorderColor = [ p.base09 "bold" ];
          inactiveBorderColor = [ p.base03 ];
          searchingActiveBorderColor = [ p.base0A "bold" ];
          optionsTextColor = [ p.base0D ];
          selectedLineBgColor = [ p.base01 ];
          defaultFgColor = [ p.base05 ];
          unstagedChangesColor = [ p.base08 ];
          cherryPickedCommitFgColor = [ p.base0B ];
          cherryPickedCommitBgColor = [ p.base0D ];
        };
      };
    };
  };
}
