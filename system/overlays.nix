{ config, lib, pkgs, ... }:

{
  # ── Overlays ────────────────────────────────────────────────────────
  nixpkgs.overlays = [ (
    final: prev: {
      # paperless-ngx: re-disable a flaky test the nixpkgs 3.1.3 bump dropped.
      # `testNormalOperation` is a non-deterministic count assertion (was
      # "4 != 3" on 3.0.5, now "12 != 11" on 3.1.3) that upstream already had in
      # disabledTests for 3.0.5 and silently dropped when bumping to 3.1.3 —
      # 3266 pass, this one fails, breaking atilla's build and stalling the
      # flake-bot lock. `-k` deselection is harmless on versions where the test
      # is absent, so this is safe to leave until upstream re-disables it.
      paperless-ngx = prev.paperless-ngx.overrideAttrs (oldAttrs: {
        disabledTests = (oldAttrs.disabledTests or [ ]) ++ [ "testNormalOperation" ];
      });

      # pyopenjtalk-plus (calibre → piper-tts → here): one test pins the old
      # TypeError wording ("must be str", now "Expected str, got int"); 1678
      # others pass. Broke loki + atilla on nixpkgs 02c087f (2026-10-20) and
      # stalled the flake-bot lock. Drop once nixpkgs fixes the test.
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyfinal: pyprev: {
          pyopenjtalk-plus = pyprev.pyopenjtalk-plus.overridePythonAttrs (old: {
            disabledTests = (old.disabledTests or [ ]) ++ [
              "test_run_njd_from_mecab_invalid_input_should_not_break_next_call"
            ];
          });
        })
      ];

      # calibre 9.16.0 on nixpkgs 02c087f: test_file_removal regressed (spine
      # lacks titlepage.xhtml) and test_speech_dispatcher can't import speechd
      # because nixpkgs omits it from installCheckInputs. 671 others pass. The
      # exclusion list is a let-binding inside installCheckPhase, so append to
      # the command itself. Drop once nixpkgs fixes either.
      calibre = prev.calibre.overrideAttrs (oldAttrs: {
        installCheckPhase = builtins.replaceStrings
          [ "python setup.py test " ]
          [ "python setup.py test --exclude-test-name test_file_removal --exclude-test-name test_speech_dispatcher " ]
          oldAttrs.installCheckPhase;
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
