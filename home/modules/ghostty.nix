# Ghostty next to kitty, as a trial; kitty stays the default terminal
# (Super+Return). Colours and font come from Stylix (targets.ghostty in
# theme.nix). Settings mirror kitty.nix.
{ ... }:

{
  programs.ghostty = {
    enable = true;
    settings = {
      window-padding-x = 5;
      window-padding-y = 3;
      confirm-close-surface = false;
      copy-on-select = "clipboard";
    };
  };
}
