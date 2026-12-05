{ config, lib, pkgs, ... }:

{
  # ── Overlays ────────────────────────────────────────────────────────
  nixpkgs.overlays = [ (
    final: prev: {
      # paperless-ngx: `testNormalOperation` is a non-deterministic count
      # assertion ("4 != 3" on 3.0.5, "12 != 11" on 3.1.3) that nixpkgs stopped
      # disabling. atilla's paperless never comes from Hydra (the OCR language
      # override rebuilds it), so a bad roll stalls the flake-bot lock.
      paperless-ngx = prev.paperless-ngx.overrideAttrs (oldAttrs: {
        disabledTests = (oldAttrs.disabledTests or [ ]) ++ [ "testNormalOperation" ];
      });

      # bambu-studio: some translation units peak at ~5 GB in cc1plus, so at
      # genghis's 32 cores ninja OOM-kills the build on 62 GB with no swap
      # (2026-11-22). Unfree, so Hydra never caches it and it always builds
      # here; cap the job count instead of lowering nix.settings.cores fleet-wide.
      bambu-studio = prev.bambu-studio.overrideAttrs (oldAttrs: {
        preBuild = (oldAttrs.preBuild or "") + ''
          if [ "$NIX_BUILD_CORES" -eq 0 ] || [ "$NIX_BUILD_CORES" -gt 8 ]; then
            NIX_BUILD_CORES=8
          fi
        '';
      });

      # Dolphin fix for MIME apps support
      # https://discourse.nixos.org/t/dolphin-does-not-have-mime-associations/
      # The stylesheet draws the lines between the sidebar and the file view and
      # under the toolbar, which the Kvantum theme leaves invisible.
      kdePackages = let
        line = "#${(import ../home/palette.nix).base03}";
        dolphinQss = prev.writeText "dolphin.qss" ''
          QMainWindow::separator { background-color: ${line}; width: 2px; height: 2px; }
          QToolBar { border: none; border-bottom: 2px solid ${line}; }
        '';
      in prev.kdePackages.overrideScope (kfinal: kprev: {
          dolphin = kprev.dolphin.overrideAttrs (oldAttrs: {
            nativeBuildInputs = (oldAttrs.nativeBuildInputs or []) ++ [ prev.makeWrapper ];
            postInstall = (oldAttrs.postInstall or "") + ''
              wrapProgram $out/bin/dolphin \
                --set XDG_CONFIG_DIRS "${kprev.plasma-workspace}/etc/xdg:$XDG_CONFIG_DIRS" \
                --set XDG_MENU_PREFIX "plasma-" \
                --run "${kprev.kservice}/bin/kbuildsycoca6 --noincremental ${kprev.plasma-workspace}/etc/xdg/menus/plasma-applications.menu" \
                --add-flags "-stylesheet ${dolphinQss}"
            '';
          });
        });
    }
    )
  ];
}
