{ config, lib, pkgs, ... }:

{
  # ── Imports ──────────────────────────────────────────────────────────
  imports = [
    ./hardware-configuration.nix
    ../../system/profiles/base.nix
    ../../system/profiles/desktop.nix
    ../../system/profiles/x86/gaming.nix
    ../../system/profiles/x86/desktop.nix
    ../../system/profiles/x86/virtualisation.nix
  ];

  # ── Boot & Kernel ───────────────────────────────────────────────────
  boot = {
    loader.systemd-boot.enable = true;
    # The ESP is only 256 MB, 51 MB of which is Windows (EFI/Microsoft, plus the
    # legacy BIOS-mode Boot/ + bootmgr + BOOTNXT), leaving ~205 MB. A generation
    # is ~75 MB: 14 MB bzImage + 61 MB initrd (systemd initrd + plymouth +
    # firmware). So 2 sets fit with ~55 MB spare and 3 do not — 3 was survivable
    # only while nix-collect-garbage kept fewer than 3 generations around, and
    # the first rebuild that actually had 3 ran the ESP out of space mid-write.
    # The installer garbage-collects before it writes, so the limit is the cap
    # on peak usage, not just on steady state.
    loader.systemd-boot.configurationLimit = 2;
    loader.efi.canTouchEfiVariables = true;

    kernelPackages = pkgs.linuxPackages_latest;

    # Lunar Lake xe GGTT hang (https://gitlab.freedesktop.org/drm/xe/kernel/-/work_items/7513)
    # is fixed upstream in 7.3 (a196406a + 0687ec06); loki carried a forcewake
    # kernel patch until then. These stay as a canary for the first weeks on an
    # unpatched kernel: a recurrence reboots in 10s instead of freezing, and shows
    # up in `journalctl --list-boots`. Remove after ~2026-11-07 if it's been clean.
    kernelParams = [
      "nmi_watchdog=1"              # Helps detect hard lockups
      "panic=10"                    # reboot after 10s when lockup occurs
      # https://forum.level1techs.com/t/suspend-w-linux-on-lunar-lake-2024-msi-prestige-13-ai-evo-a2vm/
      # "intel_idle.max_cstate=1  " # no effect
      # "xe.enable_psr=0"             # disable psr
      # "xe.enable_dc=0"              # disable display power states
    ];

    kernel.sysctl."kernel.sysrq" = 1;

    # 15min window to decrypt luks before safe mode vs 90s default
    initrd.systemd.settings.Manager.DefaultTimeoutStartSec = "15min";

    plymouth = {
      # Fix for pixelated splash screen on HiDPI displays
      extraConfig = ''
        DeviceScale=1
      '';
    };
  };

  # ── Networking ──────────────────────────────────────────────────────
  networking.hostName = "loki";
  # routing rules to access cmu resources directly when using cmu vpn + tailscale exit node
  networking.localCommands = ''
    ${pkgs.iproute2}/bin/ip rule add to 128.2.0.0/16 lookup main priority 90 2>/dev/null || true
    ${pkgs.iproute2}/bin/ip rule add to 128.237.0.0/16 lookup main priority 90 2>/dev/null || true
    ${pkgs.iproute2}/bin/ip rule add to 192.12.32.24/32 lookup main priority 90 2>/dev/null || true
    # lafayette advertises the US LAN and table 52 outranks main, so on that wifi
    # LAN peers were reached via tailscale0 (breaks LocalSend). suppress_prefixlength 0
    # only wins while main holds the connected /24; off-LAN it falls through to table 52.
    ${pkgs.iproute2}/bin/ip rule add to 10.20.20.0/24 lookup main suppress_prefixlength 0 priority 90 2>/dev/null || true
  '';
  # the waybar exit-node toggle runs `tailscale set` unprivileged; a re-login
  # (`sudo tailscale up/login`) silently drops the operator pref and breaks it
  services.tailscale.extraSetFlags = [ "--operator=ucorne" ];

  # ── SSH ─────────────────────────────────────────────────────────────
  # Tailnet-only: a laptop sits on untrusted wifi, so :22 stays closed
  # everywhere except tailscale0.
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
    };
  };
  networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 22 ];

  # ── Locale & Input ──────────────────────────────────────────────────
  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";
  services.xserver.xkb.layout = "us";

  # ── Hardware ────────────────────────────────────────────────────────
  hardware.enableRedistributableFirmware = true;

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver     # VA-API (iHD) userspace
      vpl-gpu-rt             # oneVPL (QSV) runtime
      intel-compute-runtime  # OpenCL (NEO) + Level Zero for Arc/Xe
    ];
  };

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD";
    VDPAU_DRIVER = "va_gl";
  };

  # Trackpad
  services.libinput.enable = true;

  # Fingerprint scanner
  services.fprintd.enable = true;
  # Use fingerprint for polkit prompts eg for bitwarden
  security.pam.services.polkit-1.fprintAuth = true;
  # Disable for greetd as login keyring will ask for password anyways.
  security.pam.services.greetd.fprintAuth = false;

  # Trial session next to Hyprland, with Noctalia as its shell
  # (home/modules/niri.nix). useNautilus off: the file chooser is KDE's, as on
  # Hyprland.
  programs.niri = {
    enable = true;
    useNautilus = false;
  };
  # Noctalia's battery widget reads UPower; waybar reads sysfs and never needed it.
  services.upower.enable = true;

  # Thermald is enabled by nixos-hardware/lenovo-thinkpad-x1-13th-gen
  # Potential slowness after sleep fix
  # https://bbs.archlinux.org/viewtopic.php?id=304818
  services.thermald.ignoreCpuidCheck = true;

  # Thunderbolt
  services.hardware.bolt.enable = true;

  # Copilot key → a plain second Super. Firmware sends LEFTMETA+LEFTSHIFT+F23 as
  # a *held* chord (libinput debug-events shows press/release 2.7s apart, so it
  # tracks the physical key rather than firing a one-shot burst). Super is
  # therefore already being sent — all this does is swallow the LEFTSHIFT and F23
  # riding along with it, leaving a bare Super held for as long as the key is.
  # Scoped to the internal keyboard's id so an external USB keyboard is never
  # grabbed — that also leaves you a working keyboard if this ever misbehaves.
  services.keyd = {
    enable = true;
    keyboards.internal = {
      ids = [ "0001:0001" ];
      settings = {
        # leftshift is now a chord member, so it gets buffered on every press;
        # 20ms is far more than the firmware needs (all three land in the same
        # millisecond) and keeps that buffering imperceptible.
        global.chord_timeout = 20;
        main."leftshift+f23" = "noop";
      };
    };

    # Fn-row media keys. The Fn row does NOT come from the AT keyboard above —
    # everything except F9 is emitted by the ThinkPad Extra Buttons ACPI device,
    # hence the separate section (keyd requires a device id appear in exactly one
    # config).
    keyboards.thinkpad-extra = {
      ids = [ "17aa:5054" ];
      settings.main = {
        f16 = "previoussong";   # F10, silkscreened prtsc
        f23 = "playpause";      # F11, silkscreened snipping tool
        favorites = "nextsong"; # F12, silkscreened star
      };
    };
  };

  # ── Packages ────────────────────────────────────────────────────────
  environment.systemPackages = with pkgs; [
    nvtopPackages.intel
  ];

  # ── Power Management ────────────────────────────────────────────────
  powerManagement.enable = true;
  services.tlp = {
    enable = true;
    settings = {
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
    };
  };

  # ── Memory ──────────────────────────────────────────────────────────
  # Swapping to the LUKS+LVM partition stalled Hyprland on page-ins (input froze,
  # then a held key autorepeated in the client) whenever a long-lived Brave tab
  # ballooned. zram swaps in microseconds instead. The lvm-swap LV is dropped
  # rather than kept as low-priority overflow: earlyoom only fires once free RAM
  # *and* free swap are both low, so 32 GB of slow swap behind zram would let the
  # box thrash on disk long before it ever acted. The LV is left in place for
  # hibernation if that's ever wanted.
  swapDevices = lib.mkForce [ ];
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };
  # Kernel docs' recommendation for in-memory swap: reclaiming anon pages into
  # zram is cheaper than dropping page cache that has to come back from disk.
  boot.kernel.sysctl."vm.swappiness" = 180;

  services.earlyoom = {
    enable = true;
    freeMemThreshold = 5;
    freeSwapThreshold = 10;
    enableNotifications = true;
    # Chromium gives renderers oom_score_adj 300 vs 200 for the browser process,
    # so the bloated tab is the natural pick; this only keeps the session itself
    # off the list.
    extraArgs = [
      "--avoid" "^(\\.Hyprland-wrapp|Hyprland|keyd|pipewire|pipewire-pulse|wireplumber|waybar|greetd|systemd)$"
    ];
  };

  # ── Distributed builds — offload to genghis ─────────────────────────
  # Key generated once with:
  #   sudo ssh-keygen -t ed25519 -N "" -f /root/.ssh/id_ed25519_builder
  # Pubkey added to genghis's nix-builder user's authorized_keys.
  #
  # publicHostKey pins genghis's SSH host identity declaratively, so
  # nix-daemon doesn't consult /root/.ssh/known_hosts. Survives genghis
  # rebuilds (host keys aren't in the nix store). Regenerate with:
  #   ssh genghis 'base64 -w0 /etc/ssh/ssh_host_ed25519_key.pub'
  nix.distributedBuilds = true;
  nix.settings.builders-use-substitutes = true;
  nix.buildMachines = [{
    hostName = "genghis";
    protocol = "ssh-ng";
    sshUser = "nix-builder";
    sshKey = "/root/.ssh/id_ed25519_builder";
    publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUVJSUhOUTlNeUFLcXhnYjZVOHVmOG5zMysxNEI2VzdSVlBROEYxWnR3ZFUgcm9vdEBuaXhvcwo=";
    systems = [ "x86_64-linux" "i686-linux" ];
    maxJobs = 8;
    speedFactor = 4;
    supportedFeatures = [ "kvm" "nixos-test" "big-parallel" "benchmark" ];
  }];

  # ── Metrics ─────────────────────────────────────────────────────────
  # node exporter + the tailscale0-only firewall rule come from
  # system/modules/metrics.nix. Scraped by atilla over the tailnet, so it
  # works off-LAN too — though the target is labelled role="laptop" there and
  # is deliberately exempt from the up == 0 page.
  services.prometheus.exporters.smartctl.enable = true;

  # ── System ─────────────────────────────────────────────────────────
  system.stateVersion = "25.11";
}

