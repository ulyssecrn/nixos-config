{ config, pkgs, ... }:

{
  home.packages = with pkgs; [
    brightnessctl
    webex                            # x86_64-only + unfree, so loki-local (not shared desktop.nix; odin is aarch64)
  ];

  imports = [
    ../../../home/profiles/base.nix
    ../../../home/profiles/desktop.nix
    ../../../home/profiles/x86/desktop.nix
    ../../../home/modules/herdr.nix
    ../../../home/modules/claude-code-router.nix
    ../../../home/modules/skills/playwright.nix
    ./modules/hyprland.nix
    ./modules/waybar.nix
    ../../../home/modules/niri.nix
    ../../../home/modules/noctalia.nix
  ];

  # Hovering a pane focuses it (upstream request: herdr discussion #1195).
  # The mouse is handled client-side, so `herdr --remote` gets it too. If a
  # herdr bump stops the patch applying, the flake-bot build gate fails.
  programs.herdr.package = pkgs.herdr.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./herdr-focus-follows-mouse.patch ];
  });
}
