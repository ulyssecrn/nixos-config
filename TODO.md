# TODO

Single source of truth for pending work and next actions across the fleet
(atilla, genghis, hannibal, lafayette, loki, odin). Distilled and agent-facing — the
deeper "why" for each item lives in the relevant module's header comment and in
git history.

Convention: keep this current. When an item is done, **delete it** (git is the
record). Add new work here rather than scattering it across other files.


## Active projects

- [ ] **atilla: pull the dead-weight Samsung 980 NVMe** next time someone is
  on site. Root + `/boot` moved to the 870 QVO 2TB on 2026-11-15
  (`btrfs replace`, 0 errors) after the 980 logged media errors (13 → 15 on
  2026-11-05). Nothing references the 980 any more; its btrfs signature is
  gone and `nvme0n1p1` holds only an old copy of the ESP. Its `SsdMediaErrors` alerts are now
  noise — ignore until it's out. Still free in the box: WD Blue 500G SATA SSD
  (empty LUKS, ex-cache). Not backed up: `/var/lib/matrix-conduit`.

- [ ] **lafayette (ThinkCentre M900, US LAN 10.20.20.0/24)** — DEPLOYED as a
  base server (`hosts/lafayette/`): advertises its LAN + a US residential exit
  node, accepts the French 10.10.10.0/24 route. LUKS unlocks from a keyfile in
  the initrd (TPM is 1.2-only) — not real at-rest protection; a Tang server on
  the US LAN (`boot.initrd.clevis`) would make it so. Next, in order:
  - *Uptime Kuma* — move it here off us-vps (native `services.uptime-kuma`).
  - *ProtonVPN US exit node* — same nspawn pattern as atilla's
    `protonvpn-fr.nix`; then retire us-vps (drop its ssh alias + TODO mentions).
- [ ] **Prometheus + Grafana** — DEPLOYED on atilla
  (`hosts/atilla/services/monitoring.nix`; exporters fleet-wide via
  `system/modules/metrics.nix`). `grafana.corne.sh` / `prometheus.corne.sh`;
  Grafana on **3030**, not its default 3000 — tracearr owns that here.
  Alertmanager is loopback-only, Discord-notified. Remaining, all additive:
  - *Restic → textfile collector* — `metrics.nix` provisions
    `/var/lib/node-exporter-textfile` and enables the collector, but nothing
    writes to it yet. Having `restic-heartbeat@` also drop
    `restic_last_success_timestamp_seconds` would make backup age a real
    metric, alertable on staleness, instead of only Kuma silence-detection.
  - *rasdaemon alert* — exporter is on for atilla + genghis + lafayette, but no
    rule keys on it. As of 2026-11-15 all three expose only `python_*`/`process_*`
    series (16 samples), no `rasdaemon_*` at all. Either it only emits counters
    once the ras-mc-ctl DB has an event, or it can't read the DB. Find out which
    before writing a rule (a rule on an absent series never fires), so a second
    uncorrected machine-check (cf. genghis 2026-06-16) pages instead of
    waiting to be noticed.
  - *ZFS alerting stays with ZED* — the zfs exporter feeds dashboards only.
    Don't duplicate pool-fault notification into Alertmanager.
  - *Not scraped*: us-vps-proton, the pikvms, and the
    `atilla-proton` nspawn — each needs node_exporter installed by hand; Kuma
    already covers the two exit nodes.
- [ ] **Paperless-ngx on atilla** — DEPLOYED (`hosts/atilla/services/paperless.nix`,
  restic job `atilla-paperless` running daily). Ingestion: **direct upload only**.
  Deferred by choice, both additive:
  - *Nextcloud intake* — rejected as a folder inside Nextcloud's data dir
    (paperless deletes consumed files behind its back; `oc_filecache` only
    reconciles on `occ files:scan`). If wanted later, do it as External Storage
    (Local) pointed at `consumptionDir` with `filesystem_check_changes`, which
    also needs that path bind-mounted into the nextcloud container and the
    www-data UID 33 / paperless-user split resolved via `consumptionDirIsPublic`.
  - *IMAP ingestion* — Proton has no native IMAP and Bridge on genghis is
    loopback-only with no bind-address flag (confirmed: no `--imap-host`). Path
    is a `systemd-socket-proxyd` on genghis with `BindToDevice = "tailscale0"`
    forwarding to `127.0.0.1:1143`, then a Proton filter routing into a
    `Paperless` folder that one paperless mail rule watches.
- [ ] **Beancount ledger on atilla** — Fava is live; importers
  (`hosts/atilla/beancount/import.py`: Boursobank + Chase CSVs, rules →
  llama.cpp on genghis → smart_importer) and the 2026 ledger are staged in
  `~/Documents/Accounting/ledger/` and installed; 2026 categories reviewed.
  Personal rules live in `/var/lib/beancount/import_rules.py`, not the repo.
  Bourso and CTO history from 2020, month-end prices and monthly rent
  accrual (`recurring.py` plugin) are done. Left: La Banque Postale history
  (statements, then drop the 2025-12-31 Transit clearing), Lydia export,
  Tricount exports to split group-trip payments into the owner's share vs
  `Expenses:Friends`, FX margin on USD trades.
- [ ] **loki: niri + Noctalia trial** (2026-12-04) — second session next to
  Hyprland, picked with F3 in tuigreet (`home/modules/niri.nix`,
  `home/modules/noctalia.nix`). Colours come from `home/palette.nix`, which is
  now the single fleet palette (Stylix, statusline, pi footer, herdr, Hermes
  skin, Noctalia). Check on first login: tray icons show, lock and fingerprint
  work, lid close locks, idle lock 1 min / suspend 2 min, the desk ultrawide
  lands left. If niri sticks: drop Hyprland, waybar, dunst, hypridle, hyprlock,
  rofi. If not: delete the two modules and `programs.niri` in loki's config.
  Fleet scheme is Gruvbox dark medium since 2026-12-04, wallpaper
  `wallpapers/brooklyn-bridge.jpg` (the two hong-kong ones are now unused).
  Noctalia GUI changes override the declared config from
  `~/.local/state/noctalia/settings.toml`; fold any keeper into
  `noctalia.nix`, then clear that file.
- [ ] **Pictures → Immich** — migrate the large unsorted pictures folder on genghis
  into Immich (atilla). Blocked on the user curating the folder first.
- [ ] **Personal website** — self-hosted developer portfolio on atilla.
  Can now proceed (Pangolin handles public exposure).
- [ ] **Self-host the mesh control plane (Headscale vs NetBird)** — evaluate
  replacing Tailscale's hosted coordination server. Conclusions so far: this
  replaces **Tailscale only, not Pangolin** (public ingress stays). **NetBird**
  = full stack (management + signal + relay + a required IdP, default Zitadel) —
  heaviest, worst lock-out failure mode. **Headscale** = preferred: self-hosts
  the control plane only, keeps the official tailscale clients (just repoint
  `--login-server`), has a `services.headscale` NixOS module, no IdP. Most of
  the Tailscale features it drops (Funnel/Serve, Taildrop, TS-SSH) we already
  solve elsewhere (Pangolin/Cloudflare, LocalSend, own ssh). Exit nodes (the two
  ProtonVPN ones) reproduce as Headscale routes. Runs on ch-vps alongside
  Pangolin; existing tunnels survive if it's down (WG is P2P) — set long key
  expiry to avoid lock-out. Only worth it if the driver is sovereignty; if
  Tailscale is just working, it's a lateral move. Next: sketch the
  `services.headscale` module + one client cutover before committing.

## Atilla migrations / ops

- [ ] **sabnzbd `configFile` → `settings`** — deprecated, one eval warning. Not
  a rename: `configFile` points the service at the carried-over
  `/srv/appdata/binhex-sabnzbd/sabnzbd.ini` (servers, categories, API key,
  host_whitelist), whereas `settings` makes Nix *generate* the ini, so the whole
  thing has to be transcribed. Credentials must not land in the store — the
  module provides `secretFiles` (ini fragments merged at start, kept outside the
  store like our other `/var/lib/<svc>/env` secrets) and `secretValues`
  (placeholder substitution via `replace-secret`). Keep `allowConfigWrite = true`
  or the web UI goes read-only. Note `configFile`'s default already flips to
  `null` at `stateVersion` 26.05, so this becomes forced on the next major bump —
  atilla is on 25.11.
  No half-measures possible: while `configFile != null` the module short-circuits
  (`publicSettingsIni`/`sabnzbdIniPath` become the file, and the `config_merge.py`
  preStart only exists when it's null), so anything put in `settings` is silently
  ignored — including the module's own defaults. It's one atomic switch.

- [ ] **Calibre / calibre-web** — containerize on NixOS. Low priority. Configs
  preserved at `/srv/appdata/{calibre,calibre-web}`.
- [ ] **Jellyfin flickering thumbnails** — some library posters appear then
  disappear/flicker (distinct from the earlier stale-service-worker case where
  images were permanently missing). Flicker = image requests failing
  intermittently. Diagnose: browser F12 → Network, filter `Images`, tick
  *Disable cache*, reproduce, and read the Status column on
  `/Items/<id>/Images/Primary` — all `200` → client/render (SW/cache); `404`/`500`
  → server (missing/corrupt poster on disk, watch `journalctl -u jellyfin -f |
  grep -iE 'error|image|skia'`); `(canceled)`/`(failed)` → transport (likely
  Pangolin HTTP/2 over WG dropping concurrent image streams). Narrow first by:
  does it flicker in a private window too (→ not cache), and LAN vs Pangolin
  (only over Pangolin → tunnel).

## AI stack (genghis)

- [ ] **Hermes agent** — DEPLOYED on genghis (podman container mode →
  local llama.cpp; `hosts/genghis/services/hermes.nix`). Trialling it as a
  personal agent. Interaction = the web dashboard (genghis :9119, basic-auth login),
  reverse-proxied by atilla caddy at `hermes.corne.sh` like the other
  services. Messaging: Signal rejected (send-as-you risk on own account,
  dedicated-number friction); no Telegram (cloud). **Matrix is deployed** —
  conduit on atilla (`hosts/atilla/services/matrix.nix`), single-user,
  non-federating, reached from genghis at `http://10.10.10.10:6167`. Remaining
  candidate if alerts are wanted: **ntfy**. See [[reference_hermes_agent_nixos]].
- [ ] **Firecrawl MCP** — Hermes already uses firecrawl as its extraction backend
  (`hermes.nix`, `extract_backend = "firecrawl"`). Still missing: firecrawl-mcp
  wired as a tool for ad-hoc URL scraping, against the self-hosted instance at
  `http://host.containers.internal:3002`.
- [ ] **Codex subscription in claude-code-router** (loki,
  `home/modules/claude-code-router.nix`) — deferred on ToS grounds. Path:
  nixpkgs LiteLLM (≥1.100) has a `chatgpt` provider (device-code OAuth,
  tokens in `~/.config/litellm/chatgpt`, so no refresh fight with
  `~/.codex/auth.json`) → user service on localhost → third ccr provider +
  aliases. The catch: LiteLLM presents as the Codex CLI itself (Codex's client
  id, `originator: codex_cli_rs`), unlike opencode's sanctioned integration.
  Models are 272K, so it'd want its own launcher window like `clg`.
- [ ] **Bring up Qwen4-35B-A3B on genghis** (config written 2026-12-04: UD-IQ4_XS,
  q8_0 KV @ 294,912, ub 512, n-cpu-moe 7, llama.cpp b12974 override in
  `hosts/genghis/configuration.nix`). Live since 2026-12-04; the VRAM and
  speed probes behind 288K are recorded in the genghis comment.
  - Recall at 244K and long-prompt speed pass (genghis comment). Left: use it on
    real `clg` tasks; if it's worse than Qwen3.8-27B, revert the Qwen4 commits
    (the 3.8 GGUFs are still in `/models`).
  - Drop the llama.cpp `overrideAttrs` once nixpkgs ships ≥ b12969.
- [ ] **Trial the ccr + genghis Qwen setup** (shipped 2026-09-26: `clr`/`clg`
  in `home/modules/claude-code-router.nix`; Qwen4 since 2026-12-04, xhigh
  thinking in `clg`, projector in RAM in `hosts/genghis/configuration.nix`).
  Use it for a few days, then act on what shows up:
  - *GLM 5.3 as `clr` default* — compare with `/model kimi` / `deepseek` on
    real tasks; the default is one line (`default = "glm"`).
  - *Qwen agentic* (`clg`, opencode) — if xhigh turns feel too slow, try
    `/model qwen-high` (Qwen4 has no `medium`). On 3.8 (2026-10-04) a 10-min
    waybar debug in `clg` was ~60% xhigh decode, ~30% auto mode classifier
    calls (a second ~35K-token Qwen request per checked action, 7–33 s each),
    ~10% one full re-prefill (fixed with `cache-ram = 24576`). If `high` holds
    up, make it `clg`'s `ANTHROPIC_MODEL`; consider auto mode off in `clg`.
  - *Images in `clr`* — MiMo answers the image turn; it was rate-limited once.
    If that recurs, point `imageRoute` at `kimi`.
  - *Search* — confirm Qwen actually reaches for searxng; if not, strengthen
    `searchHint`.
  - *OpenRouter spend* — check the activity page; Kimi K3 is the pricey one.
- [ ] **LibreChat + Hermes under thinking-by-default** — both think at the
  template's default effort (`high` on Qwen4) unless they ask otherwise.
  LibreChat's preset got 32K output, but its auto-titles use a small budget and
  may come back empty; Hermes sets no max_tokens. Untested — run one chat in
  each.
- [ ] **Drop genghis's gaming leftovers** — it's headless now (GPU is
  llama.cpp's), but still imports `system/profiles/x86/gaming.nix`,
  `./services/gaming.nix` and enables `programs.alvr`.

## Watch / blocked (no action unless triggered)

- **hermes-agent nixpkgs pinned to `02c087f`** (`nixpkgs-hermes` in
  `flake.nix`) — hermes's `nix/pm-packages.nix` applies a patchelf fix
  written for 0.19.x, and nixpkgs went back to 0.15.2 in Nov 2026, so on our
  nixpkgs the patch fails and the genghis build breaks. Once upstream gates the
  patch on the patchelf version (or nixpkgs moves to a patchelf that includes the
  fix), switch back to `inputs.nixpkgs.follows = "nixpkgs"` and drop
  `nixpkgs-hermes`. hermes-agent itself is also pinned to `4b40ffb` because
  `f578714` (2026-11-15) has a stale `hermes-tui` pnpmDeps hash. Unpin once a
  newer upstream rev builds; the bot won't bump hermes until then.

- **flake-bot's nix-update is patched** (`hosts/genghis/services/flake-bot.nix`)
  — nix-update 1.16.0 gets the flake's store copy from `nix flake metadata`,
  which no longer copies it as of Nix 2.35, so `nix-update --flake` died with
  `opening file "/nix/store/...-source"` (2026-11-21 run). The patch makes it use
  `nix flake archive`. Drop the override once upstream nix-update fixes it, and
  check after each nix-update version bump (`--replace-fail` breaks the build if
  the line changes).

- **lazyvim-nix pinned to `5fd3c18`** (`flake.nix`) — `30f8896` (#115) names
  dev-path dirs `owner--repo`, which breaks lazy.nvim's module→plugin lookup:
  nvim errors on start with "Failed to run `config` for lualine.nvim" (trouble
  `sources/init.lua:41`). Unpin once pfassina/lazyvim-nix#119 (issue #117)
  merges; the bot won't bump lazyvim until then.

- **loki LNL xe hang canary** (`hosts/loki/configuration.nix`) — forcewake
  kernel patch dropped 2026-10-24 now that 7.3 carries the upstream fix.
  `nmi_watchdog=1` + `panic=10` stay as a canary; if `journalctl --list-boots`
  shows no unexpected reboots ~2 weeks after the first boot on the unpatched
  kernel, delete them and this item. As of 2026-11-05 loki hadn't rebooted
  since 2026-10-22, so it was still running the patched kernel and the clock
  hadn't started.

- **claude-code-router 2.0.0 workarounds** (`home/modules/claude-code-router.nix`)
  — its image agent is broken for streamed responses (raw bytes into a text SSE
  parser → empty stream), and it can't parse Claude Code's JSON
  `metadata.user_id` (it splits on `_session_`). Images are routed by the
  custom router instead. On a ccr bump, re-test images in `clr` before trusting
  any changelog; the router approach keeps working either way.

- **freecad dropped on unstable again** (`home/profiles/desktop.nix`) — the
  2026-10-10 nixpkgs bump broke vtk 9.5.2 at configure time (`Could NOT find
  PEGTL`, from `ThirdParty/pegtl`), failing the 2026-10-11 flake-bot loki build.
  freecad is the sole consumer of vtk fleet-wide. Re-add the `freecad` line once
  nixpkgs fixes vtk (watch for a `pegtl` buildInput). No overlay: overriding vtk
  means compiling vtk + freecad locally, Hydra won't have them.

- **loki `/boot` ESP is only 256 MB** (Windows-made, dual-boot). Fixed the
  fill-up that broke `nrs` by lowering `systemd-boot.configurationLimit` 10 → 3
  (each kernel+initrd is ~70 MB; GC never prunes `/boot`, `configurationLimit`
  does). If the 3-generation ceiling ever bites, the clean enlargement is a
  separate **XBOOTLDR** partition carved from the Linux side (leaves the
  BitLocker Windows partitions untouched) — growing `p1` in place is blocked by
  the adjacent BitLocker partition. Live-USB job; not worth it unless it annoys.
- **sabnzbd fully-declarative** (deferred; act only when nixpkgs removes the
  deprecated `configFile`) — we intentionally keep `configFile` pointing at the
  reused binhex `sabnzbd.ini`. Going declarative = translate the ini into
  `services.sabnzbd.settings`, externalize Newshosting creds + API key via
  `secretFiles`, and relocate state `/srv/appdata/binhex-sabnzbd` → `/var/lib/sabnzbd`
  (queue/history). Real work + breakage risk (module option defaults clobber
  port/host/inet_exposure); the deprecation warning is harmless until removal.
- **Loki CPU stuck at 400 MHz** — the thermald-flag fix FAILED. Next experiment:
  disable TLP and observe. Still need to know whether it hits on AC, battery, or
  both. ThinkPad X1 Gen 13 / Lunar Lake firmware quirk.
- **Loki waybar power-profile toggle** — deferred until the throttle experiment
  resolves; would need TLP → power-profiles-daemon (the two conflict).
- **hyprpolkitagent fingerprint prompt** — renders password-only with a broken
  first submit. Candidate swap: `kdePackages.polkit-kde-agent-1`. Living with it.
- **genghis MCE** — one uncorrected machine-check on 2026-06-16 (looked
  spurious). If a second lands within a month or two, escalate (EXPO→JEDEC, PBO,
  memtest86, PSU under load). One-off → leave alone.
- **`home/modules/herdr.nix` is imported per-host, not from `home/profiles/base.nix`**
  — `programs.herdr` is home-manager **master**-only; it's still absent from
  `release-26.05`, so hannibal's move off 25.11 did NOT unblock this. Fold it
  into base.nix once the module lands on a release branch (or hannibal moves to
  master HM, which nixos-raspberrypi's release-pinned nixpkgs makes unwise).

## Reliability & CI

- [ ] **genghis `nix-serve` wedges and stalls the whole fleet** — observed
  2026-08-31. Symptom: any `nix` command on any host sits at 0% CPU for
  minutes, then prints `unable to download 'http://genghis:5000/<hash>.narinfo':
  Timeout was reached (28) Operation too slow. Less than 1 bytes/sec transferred
  the last 300 seconds`. `nix-serve` still reports `active`; the tell is a pile
  of long-lived `nix ... dump-path` children plus `CLOSE-WAIT` sockets on
  `10.10.10.9:5000` from atilla. Because `system/profiles/base.nix` points every
  host — genghis included — at `http://genghis:5000`, one wedged nix-serve
  blocks *evaluation* fleet-wide, not just downloads.
  `nix.settings.connect-timeout = 5` doesn't help: it bounds the TCP connect,
  not a stalled transfer. Workaround while debugging: append
  `--option substituters 'https://cache.nixos.org'` to bypass it.
  Done: `stalled-download-timeout = 30` (a wedge now degrades in seconds), and
  genghis ranked after cache.nixos.org (`?priority=50`) so off-LAN hosts only
  pull what upstream lacks — "slow from the US" was this, not a wedge.
  Still to weigh: nix-serve `Restart=` + watchdog, or drop genghis from its
  *own* substituter list, which buys nothing.

- [ ] **flake-bot: prebuild aarch64 hosts** — odin/hannibal are only *eval*-gated
  (genghis is x86_64). To actually cache their closures, add
  `boot.binfmt.emulatedSystems = [ "aarch64-linux" ]` on genghis (slow QEMU) and
  build them in `flake-bot.nix`. Deferred — neither has a custom kernel.
- [ ] **Pre-commit linting (statix + alejandra)** — both tools are already
  declared in `home/modules/neovim.nix` but only run inside neovim. Wire them
  up as pre-commit hooks (or a `flake.checks` lint step) so formatting and
  linting is enforced on every commit, not just when editing in neovim.

## Optional repo refactors (only if the duplication bites)

- **LLM model id lives in 5 places** (best payoff) — `Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf` +
  the genghis endpoint repeat in `hosts/genghis/configuration.nix` (llama-cpp),
  `hosts/genghis/services/librechat.nix`, `home/modules/opencode.nix` (opencode),
  `home/modules/vscode.nix` (Copilot BYOK) and `home/modules/pi.nix`. A model bump = 5 edits. Needs a
  flake-level attr or a tiny shared module.
  Confirmed by the 2026-08-15 3.6→3.8 bump: it was actually 6 files once
  `hermes.nix` (model label) and `README.md` are counted.
- **LSIO container boilerplate** — `TZ`/`PUID`/`PGID`/`UMASK` +
  `RequiresMountsFor` copy-pasted across ~7 atilla containers.
- **Two fleet IP maps** — `system/profiles/base.nix` (`networking.hosts`) vs
  `home/profiles/base.nix` (ssh `settings`). Cosmetic; they serve different
  layers (NSS vs ssh).
- **Discord → Matrix for notifications** (vague, not scheduled) — consumers are
  `system/modules/restic-notify.nix`, `hosts/genghis/services/flake-bot.nix`,
  `hosts/atilla/services/zed.nix` (slack-format zedlet), plus Sonarr/Radarr and
  Uptime Kuma configured in their own UIs. Only partially sensible: conduit runs
  *on atilla*, so anything that fires while atilla is down (Kuma, restic, ZED)
  must stay on an off-atilla channel — Discord's whole value here is being
  external. Safe to move: flake-bot (genghis, never urgent) and Sonarr/Radarr
  (app events) via their Custom Script notifier. Kuma has native Matrix, the
  curl-based ones are a one-line swap to `/_matrix/client/v3/rooms/{room}/send/
  m.room.message`. Doing the whole lot properly means a homeserver off atilla
  (ch-vps, next to Pangolin). Also verify Element push actually works —
  conduit's push support is its weak spot.

## Recently shipped (don't re-propose)

- hyprlock PAM (`security.pam.services.hyprlock.fprintAuth = false` in
  `system/profiles/desktop.nix`). hyprlock is enabled via home-manager only, which
  can't write `/etc/pam.d`, so it fell back to the `su` stack — every unlock failed
  and *leaked a live hyprlock*, which then made hypridle's `pidof hyprlock` guard
  suppress all later locks (symptom: lid close didn't lock, manual `hyprlock` did).
  Second half of the fix: the CMU krb5 stack must be forced off for hyprlock too
  (`rules.auth.{krb5,ccreds-validate,ccreds-store}.enable = mkForce false`) —
  pam_ccreds' helper binary isn't installed and hyprlock segfaults in
  `CPam::auth()` walking past it, leaking a hyprlock and re-arming the same trap.
  `fprintAuth` must stay **false**: it defaults to `services.fprintd.enable`, and
  hyprlock drives the reader itself via `auth.fingerprint`. Also dropped the
  duplicate `hypridle` from hyprland `exec-once` (both hosts already set
  `services.hypridle.enable`) and added the `pidof` guard to the idle listener.

- immich **2.7.5 → v3.0.2** + all three images pinned to explicit tags (was
  floating `:release`/`:release-cuda`): `immich-server:v3.0.2`,
  `immich-machine-learning:v3.0.2-cuda`, `postgres:16-vectorchord0.4.3-pgvectors0.3.0`.
  Clean bump — already on VectorChord (no pgvecto.rs→VectorChord migration). Both
  immich and nextcloud+mariadb stay OUT of container auto-update: update by hand,
  one step at a time, snapshot first (btrfs cold-copy of `/var/lib/postgresql/immich`
  + `zfs snapshot tank/immich`) — migrations are one-way, snapshot rollback is the
  only way back. Nextcloud can't skip majors.
- sabnzbd + sonarr + radarr → **native** (off LSIO/binhex containers). Pattern:
  point the module `configFile`/`dataDir` at the existing `/srv/appdata/<app>`,
  `group = "users"` + `UMask 0002` for shared-gid-100 hardlinks, bind `/srv/media`
  (or `/srv/media/usenet`) into the unit namespace so the DB/ini's `/media/...`
  paths resolve unchanged, chown config off uid 99. Prowlarr (still in qbit's VPN
  netns) reaches the native arrs at the podman bridge gateway `10.88.0.1`, NOT the
  host LAN IP (hairpin fails); download clients set per-arr at `localhost`, not
  synced from Prowlarr. Remaining containers are deliberate keepers.
- seerr (native `services.seerr`, /var/lib/jellyseerr, backed up via restic).
- Container auto-update (weekly `podman-auto-update.timer` in
  `system/profiles/x86/containers.nix`, opt-in via `io.containers.autoupdate =
  "registry"` label). Labeled: **qbittorrent, prowlarr, tracearr** on atilla, and
  every `:latest` image on genghis (librechat, rag-api, tei, firecrawl-api/
  playwright/nuq-postgres, chromadb). tracearr is
  an *accepted risk* — its bundled postgres could break on a major bump, but it's
  non-critical + replaceable (pg_upgrade or wipe `/srv/appdata/tracearr/postgres`
  to fix). Deliberately NOT labeled (critical coupled DBs, update by hand w/
  backup): **immich, nextcloud+mariadb**. prowlarr got `PartOf =
  podman-qbittorrent.service` so it re-joins the netns when a qbit auto-update
  restarts it.

- flake-bot — weekly (Sat) auto flake update on genghis, gated on building all
  x86_64 hosts + evaling aarch64, pushes lock only when green, Discord-notified.
  Serves prebuilt closures via nix-serve binary cache; fleet-wide GC + optimise.
- genghis binary cache (`nix-serve` :5000) + cache client trusted fleet-wide.
- atilla public path: Cloudflare Tunnel → Pangolin (ch-vps), then newt →
  kernel-WireGuard (newt's userspace proxy capped ~7 Mbps; WG ~270 Mbps). LTS
  kernel pin (ZFS-compat); GPU containers (immich, jellyfin) ordered after the
  nvidia CDI generator so they stop racing it at boot.
- Nextcloud off LSIO → official `nextcloud:*-apache` image (web + cron + redis
  containers), watchdog replaced by systemd StartLimit; MariaDB + data kept.
- ProtonVPN exit nodes — both live + Kuma-monitored (US on the IONOS VPS, FR as
  nspawn `atilla-proton`).
- Stylix on loki + odin (kitty / gtk / qt / dunst / btop / vscode / opencode).
- restic backups (atilla + genghis), ZFS autoScrub + heartbeat, Kuma wiring.
  Now self-verifying: weekly `restic check` (structural) + monthly
  `check --read-data-subset=5%` (bitrot) on the shared B2 repo, both wired to the
  failure notifier (`restic.nix`, `mkMaintenance` helper). Restore-drilled
  2026-07-11 — immich `admin/2026` and the full nextcloud snapshot both restored
  byte-identical from B2. NB restore drills must pass `--tag <job>`; the module
  wrappers preset repo+password only, so bare `restore latest` grabs the newest
  snapshot repo-wide (the 04:00 nextcloud one).
