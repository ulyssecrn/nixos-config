# Shared Stylix core: the fleet palette (home/palette.nix) plus the TUI targets (btop,
# opencode) that apply to both desktop and headless hosts. Imported by the
# desktop profile (loki, odin) and directly by the headless servers (atilla,
# genghis); desktop hosts layer the GUI targets, fonts, wallpaper and cursor on
# top in home/modules/theme.nix. autoEnable = false so nothing is themed
# implicitly.
#
# NOT imported on hannibal: it's pinned to stable home-manager (release-26.05),
# and the unstable Stylix module references HM options that don't exist there
# (e.g. programs.neovim.initLua via its neovim target) — importing it at all
# breaks eval, even with the target disabled. Fold hannibal in once it moves off
# stable. Its btop keeps the bundled gruvbox_dark via the mkDefault in btop.nix.
#
# stylix.image is deliberately unset: Stylix only needs it when no base16Scheme
# is given (it derives one from the image). We give the scheme inline, so the
# headless hosts (atilla, genghis) need no wallpaper.
{ config, lib, pkgs, inputs, ... }:

{
  imports = [ inputs.stylix.homeModules.stylix ];

  # Stylix's opencode target still sets programs.opencode.tui, which OpenCode 2
  # ignores. Its themes/stylix.json is fine, only the selector moved to cli.json.
  programs.opencode.tui = lib.mkForce { };
  programs.opencode.cli.theme = { name = "stylix"; mode = "dark"; };

  stylix = {
    enable = true;
    # Stylix and HM both track master here, so this only fires in the lag after
    # an HM release bump before Stylix bumps its own.
    enableReleaseChecks = false;
    polarity = "dark";
    autoEnable = false;

    base16Scheme = import ../palette.nix;

    # TUI targets — themed on every Stylix host, including the SSH-only servers.
    # btop and opencode are both installed fleet-wide (via base.nix), so their
    # themes belong in the core rather than the desktop layer. (hannibal has no
    # Stylix, so its opencode just uses the default theme — see the header note.)
    #
    # Neovim is deliberately NOT a Stylix target. LazyVim gets the full
    # gruvbox.nvim colorscheme instead (neovim.nix), with rich per-group
    # highlighting (treesitter, LSP, plugin accents). Stylix's neovim target only
    # generates a base16 16-colour scheme (mini.base16), a flat approximation.
    targets = {
      btop.enable = true;
      opencode.enable = true;
    };
  };
}
