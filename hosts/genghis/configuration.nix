{ config, pkgs, ... }:

{
  # ── Imports ──────────────────────────────────────────────────────────
  imports =
    [
      ./hardware-configuration.nix
      ./boot.nix
      ../../system/profiles/base.nix
      ../../system/profiles/server.nix
      ../../system/profiles/x86/gaming.nix
      ../../system/profiles/x86/virtualisation.nix
      ../../system/profiles/x86/containers.nix
      ./services/gaming.nix
      ./services/searxng.nix
      ./services/odysseus.nix
      ./services/librechat.nix
      ./services/firecrawl.nix
      ./services/restic.nix
      ./services/nix-cache.nix
      ./services/flake-bot.nix
      ./services/hermes.nix
      ./services/protonmail-bridge.nix
    ];

  # ── Boot & Kernel ───────────────────────────────────────────────────
  boot = {
    loader.systemd-boot.enable = true;
    loader.systemd-boot.configurationLimit = 10;
    loader.efi.canTouchEfiVariables = true;

    kernelPackages = pkgs.linuxPackages_latest;

    # Needed for llamacpp
    kernelModules = [ "nvidia_uvm" ];

    # Both NICs sit on 10.10.10.0/24, so each contributes an identical
    # connected route. The kernel does NOT skip a route over a carrier-less
    # link by default - it only flags it RTNH_F_LINKDOWN - so the winner was
    # whichever network-addresses-* unit installed its route last. On
    # 2026-09-01 a `nixos-rebuild switch` restarted both units in parallel and
    # enp6s0f1 (Realtek, no cable) got its address back first: the whole /24
    # started resolving out a dead port and the box fell off the LAN 15 min
    # later, once the cached neighbour entries expired and ARP had to be
    # redone ("No route to host" to 10.10.10.11). Ordering-dependent, hence
    # intermittent. This makes the choice depend on carrier rather than unit
    # start order, and doubles as failover if the cable ever moves ports.
    kernel.sysctl = {
      "net.ipv4.conf.all.ignore_routes_with_linkdown" = 1;
      "net.ipv4.conf.default.ignore_routes_with_linkdown" = 1;
    };
  };

  # ── Networking ──────────────────────────────────────────────────────
  networking = {
    hostName = "genghis";
    dhcpcd.enable = false;
    interfaces.enp5s0.ipv4.addresses = [{
      address = "10.10.10.9";
      prefixLength = 24;
    }];
    interfaces.enp6s0f1.ipv4.addresses = [{
      address = "10.10.10.7";
      prefixLength = 24;
    }];
    # Intel (enp5s0) is the intended path. ignore_routes_with_linkdown (see
    # boot.kernel.sysctl above) only fixes the *connected* /24 route; the
    # default route is pinned `dev enp5s0`, so once enp5s0 loses carrier that
    # route is excluded too and nothing replaces it - on-subnet traffic would
    # fail over but the box would be left with no gateway at all. The higher
    # metric keeps this route inert while enp5s0 still has carrier.
    interfaces.enp6s0f1.ipv4.routes = [{
      address = "0.0.0.0";
      prefixLength = 0;
      via = "10.10.10.1";
      options.metric = "600";
    }];

    defaultGateway = {
      address = "10.10.10.1";
      interface = "enp5s0";
      metric = 100;
    };
    nameservers = [
      "10.10.10.11" # hannibal pihole
    ];
  };

  # ── Locale & Input ──────────────────────────────────────────────────
  time.timeZone = "Europe/Paris";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.supportedLocales = ["en_US.UTF-8/UTF-8" "fr_FR.UTF-8/UTF-8"];
  services.xserver.xkb.layout = "us";

  # ── Hardware ────────────────────────────────────────────────────────
  hardware.graphics = {
    enable = true;
  };

  services.xserver.videoDrivers = ["nvidia"];
  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    powerManagement.finegrained = false;
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  # ── CUDA binary cache ───────────────────────────────────────────────
  # Avoid recompiling llama-cpp (with cudaSupport) on every flake update.
  # cache.nixos.org doesn't ship unfree CUDA builds; this community cache
  # does. Genghis is the only host with CUDA, so this stays host-local.
  nix.settings = {
    substituters = [
      "https://cache.nixos-cuda.org"
    ];
    trusted-public-keys = [
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
    ];
  };

  # ── Nix remote build server ─────────────────────────────────────────
  users.users.nix-builder = {
    isNormalUser = true;
    description = "Nix remote builder";
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJoDisD1xm9oUkLXmit//UlA1NrFwPjPpAeBElYQX35d loki nix-daemon -> genghis"
    ];
  };
  nix.settings.trusted-users = [ "nix-builder" ]; # merged with base.nix's ["ucorne"]

  # ── Packages ────────────────────────────────────────────────────────
  environment.systemPackages = with pkgs; [
    dnsmasq
    nvtopPackages.nvidia
  ];

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
    };
  };

  # Qwen4-35B-A3B, Unsloth UD-IQ4_XS (2026-12-04). The tuned Qwen3.8-27B setup
  # it replaced, with its measurements, is in git history before this commit.
  #
  # WHY IT FITS 24 GB: of its 57B params, 20B are an n-gram ("engram") table
  # that only ever gets row lookups. llama.cpp leaves it mmap'd and reads rows
  # on demand (lazy-mode + per_layer_token_embd on CPU), so the page cache holds
  # the hot rows. Unsloth ships it as the quant's last file (10.73 GiB). Only
  # the first file goes to VRAM: the MoE weights plus the embedded MTP head,
  # 19.11 GiB (Unsloth's 24 GB pick).
  #
  # VRAM, measured 2026-12-04 with scripts/try-ctx.sh (q8_0 KV, ub 1024):
  #   65,536 ctx -> 21,569 MiB    131,072 ctx -> 23,173 MiB (of 24,576)
  # So ~25 KB/token (1,604 MiB per 64K), twice the per-layer KV arithmetic
  # (10 attention layers * 2 KV heads * 256 * 2 ≈ 12 KB/tok at q8_0), on top
  # of ~20.3 GiB that doesn't scale with context; 196,608 all on the GPU would
  # need ~0.2 GiB more than the card has. n-cpu-moe keeps the first N layers'
  # experts in RAM instead (~0.4 GiB each). Same probe, 300-word reply:
  #   131,072  n-cpu-moe 0   1.37 GiB free   124 tok/s
  #   196,608  n-cpu-moe 4   1.33 GiB free    99 tok/s   <- this
  #   262,144  n-cpu-moe 8   1.40 GiB free    75 tok/s
  # -20% decode for +50% context was worth it; -40% for 256K wasn't. Changing
  # ctx-size means changing the client caps too (librechat.nix, opencode.nix,
  # vscode.nix, pi.nix, clg's compact window).
  #
  # WHY NOT 4-BIT KV (unlike 3.8): KV isn't what grows. Both all-GPU tries,
  # q4_0 @ 262,144 and q8_0/q4_0 @ 196,608, died allocating the MTP context's
  # prompt compute buffer (1,037 / 804 MiB), on top of the target's own. That's
  # ≈ ubatch * ctx * 4 B per context, so it scales with ctx and ubatch, not
  # cache type. A smaller ubatch is the lever there, at some prefill cost.
  #
  # RECALL + DEPTH (RECALL=70 try-ctx.sh, this config): 160,738 tok of real
  # nixos/modules source, invented option at 70%: value and file exact, with
  # thinking off. Prefill 2,079 tok/s cold (77 s; experts in RAM didn't hurt
  # it), decode at that depth 92 tok/s on code. Short context: code 131 tok/s
  # (75% MTP acceptance), prose 96. Qwen3.8 at 222K: prefill 640, decode 33.
  #
  # WHY THE PROJECTOR IN RAM (no-mmproj-offload): ~0 VRAM instead of ~0.9 GiB;
  # an image costs a second or so of CPU encode. Text decode is unaffected.
  #
  # Single slot: agentic clients want the full KV budget per request, and
  # -np>1 silently disables MTP. Depth 2 is Unsloth's measured best for
  # Qwen4's MTP head (depth 3+ is slower).
  #
  # Thinking is ON, at the template's own default effort, `high`. Supported
  # efforts are xhigh/high/low/off, and the template RAISES on anything else
  # (including 3.8's `medium`). Clients pick per request via
  # chat_template_kwargs.reasoning_effort (clg pins xhigh). There is
  # deliberately NO server-wide reasoning_effort default any more: llama.cpp
  # merges server kwargs under request kwargs, and the template raises on
  # enable_thinking=false + any effort other than `off`. That would break
  # every client that turns thinking off the old way (atilla's beancount
  # importer). Thinking needs a big max_tokens: the answer comes after
  # </think>. Sampling is the card's thinking row.
  services.llama-cpp = {
    enable = true;
    # nixpkgs' 1.0.0 predates Qwen4 support (ggml-org/llama.cpp#33626, merged
    # 2026-12-03). Drop this override once nixpkgs ships b12969 or later.
    # Upstream moved the web UI into a multi-package ui/ tree that nixpkgs' npm
    # hook can't build. Nothing here uses the embedded UI (every client talks to
    # /v1), so it's built without one; the prebuilt-UI download is turned off
    # because the build sandbox has no network.
    package = (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (old: {
      version = "b12974";
      src = pkgs.fetchFromGitHub {
        owner = "ggml-org";
        repo = "llama.cpp";
        tag = "b12974";
        hash = "sha256-eciNOwTlAy/5aRVGewyJwHK14khsYqZ9KQ4ADmvbqk8=";
      };
      npmDeps = null;
      nativeBuildInputs = pkgs.lib.remove pkgs.npmHooks.npmConfigHook old.nativeBuildInputs;
      # ggml-cuda now includes nvml.h; the library itself is dlopen'd from the
      # driver at runtime, so only the header is needed.
      buildInputs = old.buildInputs ++ [ pkgs.cudaPackages.cuda_nvml_dev ];
      preConfigure = "";
      cmakeFlags = old.cmakeFlags ++ [
        (pkgs.lib.cmakeBool "LLAMA_BUILD_UI" false)
        (pkgs.lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
        (pkgs.lib.cmakeFeature "LLAMA_BUILD_NUMBER" "12974")
        (pkgs.lib.cmakeFeature "LLAMA_BUILD_COMMIT" "72a780e")
      ];
    });
    openFirewall = true;
    settings = {
      host = "0.0.0.0";
      port = 8080;
      # The second split (the engram) is found by name next to this one.
      model = "/models/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
      mmproj = "/models/Qwen4-mmproj-F16.gguf";
      no-mmproj-offload = true;
      lazy-mode = "on";
      override-tensor = "per_layer_token_embd=CPU";
      ctx-size = 196608;
      n-cpu-moe = 4;
      batch-size = 4096;
      ubatch-size = 1024;
      n-gpu-layers = 99;
      flash-attn = "on";
      cache-type-k = "q8_0";
      cache-type-v = "q8_0";
      parallel = 1;
      # The single slot is shared by every client (clg's side calls, LibreChat,
      # Hermes); this host-RAM cache is what restores a conversation after
      # another client took the slot. At the 8 GiB default, Qwen3.8's entries
      # (~4.5 GiB at 45K tok) evicted each other and forced full re-prefills.
      cache-ram = 24576;
      spec-type = "draft-mtp";
      spec-draft-n-max = 2;
      jinja = true;
      reasoning = "on";
      reasoning-format = "deepseek";
      temp = 1.0;
      top-p = 0.95;
      top-k = 20;
      min-p = 0.0;
      repeat-penalty = 1.0;
    };
  };

  programs.alvr = {
    enable = true;
    openFirewall = true;
  };

  # ── Tailscale ───────────────────────────────────────────────────────
  services.tailscale = {
    useRoutingFeatures = "server";
    openFirewall = true;
    extraSetFlags = [
      "--advertise-routes=10.10.10.0/24"
    ];
  };

  # ── Metrics ─────────────────────────────────────────────────────────
  # node exporter + the tailscale0-only firewall rule come from
  # system/modules/metrics.nix; these are the genghis-specific ones. Scraped
  # by atilla (hosts/atilla/services/monitoring.nix).
  services.prometheus.exporters = {
    smartctl.enable = true;   # autodiscovers; module ACLs /dev/nvme* via udev
    "nvidia-gpu".enable = true;  # 3090 — VRAM/util/temp while llama.cpp is loaded

    # rasdaemon already runs fleet-wide (base.nix, record = true); this turns
    # its event DB into metrics, so a repeat of the 2026-06-16 uncorrected
    # machine-check is a counter with a timestamp rather than a journal line.
    rasdaemon.enable = true;
  };

  # ── System ──────────────────────────────────────────────────────────
  system.stateVersion = "25.05";

}
