#!/usr/bin/env bash
# Probe how much context a llama.cpp config actually allocates on genghis's 3090.
#
# WHY THIS EXISTS: the VRAM budget on a 24 GB card is tight enough that the only
# honest way to pick `ctx-size` / `cache-type-*` is to boot it and look. Arithmetic
# gets you a candidate; this tells you whether it fits.
#
# It refuses to report a number unless the model is genuinely on the GPU. A driver
# version skew (rebuild without reboot) makes llama.cpp fall back to CPU *silently*
# — it boots, answers correctly, and every VRAM figure is meaningless. That cost a
# whole test round on 2026-08-27. See the CUDA notes in AGENTS.md.
#
# Usage: try-ctx.sh <ctx> [ubatch] [kv-type] [model-path] [-- extra llama-server flags]
#   try-ctx.sh 196608                       # q8_0 KV, ub 1024, Qwen4 UD-IQ4_XS
#   try-ctx.sh 262144 512 q5_1
#   try-ctx.sh 196608 1024 q8_0/q4_0        # K/V types differ
#   try-ctx.sh 196608 -- --n-cpu-moe 4      # experts of the first 4 layers in RAM
#   RECALL=70 try-ctx.sh 196608             # + needle at 70% of an ~85%-full context
#   MTP=0 try-ctx.sh 131072                 # without the MTP draft head
set -u

POS=()
while [ $# -gt 0 ] && [ "$1" != "--" ]; do POS+=("$1"); shift; done
[ "${1:-}" = "--" ] && shift
EXTRA=("$@")

CTX="${POS[0]:?usage: try-ctx.sh <ctx> [ubatch] [kv-type] [model-path] [-- flags]}"
UB="${POS[1]:-1024}"
KV="${POS[2]:-q8_0}"
MODEL="${POS[3]:-/models/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf}"
PORT="${PORT:-8081}"
LOGDIR="${XDG_RUNTIME_DIR:-/tmp}"
TAG=$(printf '%s' "${EXTRA[*]}" | tr -cs 'A-Za-z0-9' '_')
# --spec-type is a list, so a later "--spec-type none" adds to draft-mtp
# instead of replacing it: MTP=0 is the only way to turn it off.
SPEC=(--spec-type draft-mtp --spec-draft-n-max 2)
[ "${MTP:-1}" = 0 ] && { SPEC=(); TAG="${TAG:+$TAG-}nomtp"; }
LOG="$LOGDIR/try-ctx-$CTX-${KV//\//-}${TAG:+-$TAG}.log"

# Resolve the binary from the running unit so this doesn't rot on every rebuild.
BIN=$(systemctl show llama-cpp -p ExecStart --value 2>/dev/null \
      | grep -o '/nix/store/[^ ;]*/bin/llama-server' | head -1)
[ -x "${BIN:-}" ] || BIN=$(command -v llama-server || true)
[ -x "${BIN:-}" ] || { echo "no llama-server binary found"; exit 1; }
[ -f "$MODEL" ]   || { echo "missing model: $MODEL"; exit 1; }

# ---- preflight -------------------------------------------------------------
if ! nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits >/dev/null 2>&1; then
  echo "ABORT: nvidia-smi not working - any result would be a CPU-fallback artifact."
  nvidia-smi 2>&1 | head -2
  if [ "$(readlink -f /run/booted-system)" != "$(readlink -f /run/current-system)" ]; then
    echo "cause: rebuild since boot (booted != current system) -> REBOOT required"
  fi
  exit 1
fi
if systemctl is-active --quiet llama-cpp; then
  echo "ABORT: llama-cpp is running and holds the VRAM. Run: sudo systemctl stop llama-cpp"
  exit 1
fi
VRAM_BEFORE=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits)
echo "GPU ok (${VRAM_BEFORE} MiB in use)"
echo "binary: $BIN"

"$BIN" --host 127.0.0.1 --port "$PORT" -m "$MODEL" \
  -c "$CTX" -b 4096 -ub "$UB" -ngl 99 -fa on \
  --lazy-mode on -ot per_layer_token_embd=CPU \
  --cache-type-k "${KV%%/*}" --cache-type-v "${KV##*/}" \
  -np 1 "${SPEC[@]}" \
  --jinja --reasoning off --reasoning-format deepseek \
  --temp 0.6 --top-p 0.95 --top-k 20 --min-p 0.0 --repeat-penalty 1.0 \
  "${EXTRA[@]}" > "$LOG" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null; wait $PID 2>/dev/null' EXIT

printf "ctx=%s ub=%s kv=%s %s booting" "$CTX" "$UB" "$KV" "${EXTRA[*]}"
for _ in $(seq 1 180); do
  curl -sf "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  kill -0 $PID 2>/dev/null || { echo " DIED"; tail -15 "$LOG"; exit 1; }
  printf "."; sleep 2
done
echo " up"

# ---- refuse to report a CPU run --------------------------------------------
# Detect by VRAM delta, NOT by log grep: llama.cpp b10273 prints no per-buffer
# CUDA lines at default verbosity, so grepping for them false-positives on a
# perfectly good GPU run (learned 2026-08-27).
VRAM_AFTER=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits)
DELTA=$(( VRAM_AFTER - VRAM_BEFORE ))
if [ "$DELTA" -lt 5000 ]; then
  echo "ABORT: VRAM only grew ${DELTA} MiB - model is on CPU, result meaningless."
  grep -iE "cuda|backend|device|error" "$LOG" | head -5
  exit 1
fi
echo "VRAM delta: +${DELTA} MiB (weights are on the GPU)"

USED=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits)
awk -v u="$USED" 'BEGIN{printf "VRAM: %s MiB used / 24576  ->  %.2f GiB free\n", u, (24576-u)/1024}'
grep -iE "KV self|n_ctx +=|n_ctx_slot" "$LOG" | head -4

REPO=$(cd "$(dirname "$0")/../../.." && pwd)
JQ=$(command -v jq || echo "$(nix build --no-link --print-out-paths --inputs-from "$REPO" nixpkgs#jq.bin)/bin/jq")

# POSTs a request file, prints the server's own timings for it.
ask() {
  curl -s --max-time 1800 "http://127.0.0.1:$PORT/v1/chat/completions" \
    -H 'Content-Type: application/json' -d @"$1" > "$1.out"
  "$JQ" -r 'if .timings then .timings as $t |
      "prompt \($t.prompt_n) tok (\($t.cache_n) cached) @ \($t.prompt_per_second|floor) tok/s | " +
      "gen \($t.predicted_n) tok @ \($t.predicted_per_second|floor) tok/s | " +
      "draft \($t.draft_n_accepted // 0)/\($t.draft_n // 0) accepted"
    else "ERROR: \(.error.message // .)" end' "$1.out"
}
REQ="$LOGDIR/try-ctx-req.json"

# A few hundred tokens each: a one-word reply times a single MTP step, not
# decode (it read 8.6 tok/s on a server doing 70+). Code and prose separately,
# since MTP guesses code far better.
echo "--- decode (should be >40 tok/s on GPU) ---"
"$JQ" -n '{messages:[{role:"user",content:"Write a 300-word story about a lighthouse keeper."}],max_tokens:500}' > "$REQ"
printf 'prose: '; ask "$REQ"
"$JQ" -n '{messages:[{role:"user",content:"Write a Python module with an LRU cache class (get, put, capacity, type hints, docstrings) and pytest tests for it. Code only."}],max_tokens:700}' > "$REQ"
printf 'code:  '; ask "$REQ"

# ---- optional long-context recall: RECALL=<depth %> [FILL=<fraction of ctx>] --
# Real text, not a uniform haystack: nixos/modules source from the pinned
# nixpkgs, with one invented option planted at the given depth. Reasoning is
# off on this server, so it has to be recalled, not reasoned back out.
[ -n "${RECALL:-}" ] || { echo "log: $LOG"; exit 0; }
NP=$(nix eval --raw --inputs-from "$REPO" nixpkgs#path)
TARGET=$(awk -v c="$CTX" -v f="${FILL:-0.85}" 'BEGIN{printf "%d", c*f}')
BYTES=$(( TARGET * 35 / 10 ))   # 3.5-4.0 bytes/token on this tree (Qwen4 tokenizer)
HAY="$LOGDIR/try-ctx-haystack.txt"
NEEDLE='# nixos/modules/services/misc/tidewatch.nix
{ config, lib, ... }:
{
  options.services.tidewatch.beaconPhrase = lib.mkOption {
    type = lib.types.str;
    default = "copper-otter-4471";
    description = "Phrase the tidewatch beacon broadcasts at dusk.";
  };
}'
total=0; placed=0; : > "$HAY"
while IFS= read -r f; do
  if [ "$placed" = 0 ] && [ "$total" -ge $(( BYTES * RECALL / 100 )) ]; then
    printf '%s\n' "$NEEDLE" >> "$HAY"; placed=1
  fi
  printf '# %s\n' "${f#"$NP"/}" >> "$HAY"; cat "$f" >> "$HAY"
  total=$(( total + $(stat -c %s "$f") ))
  [ "$total" -ge "$BYTES" ] && break
done < <(find "$NP/nixos/modules" -name '*.nix' | sort)
NTOK=$("$JQ" -n --rawfile c "$HAY" '{content:$c}' \
  | curl -s "http://127.0.0.1:$PORT/tokenize" -H 'Content-Type: application/json' -d @- \
  | "$JQ" '.tokens | length')
if [ "$NTOK" -gt $(( CTX - 1500 )) ]; then
  echo "haystack is $NTOK tok, too close to ctx $CTX for the answer + follow-up: lower FILL"; exit 1
fi

Q='Above is part of the NixOS modules tree. What is the default value of the option services.tidewatch.beaconPhrase, and which file declares it? Answer in one line: <value> <file path>.'
"$JQ" -n --rawfile hay "$HAY" --arg q "$Q" \
  '{messages:[{role:"user",content:($hay + "\n\n" + $q)}],max_tokens:100,temperature:0}' > "$REQ"
echo "--- recall: ${NTOK} tok of nixos/modules, needle at ${RECALL}% (cold prefill, can take minutes) ---"
ask "$REQ"
ANSWER=$("$JQ" -r '.choices[0].message.content // ""' "$REQ.out")
echo "answer: $ANSWER"
case "$ANSWER" in
  *copper-otter-4471*tidewatch.nix*|*tidewatch.nix*copper-otter-4471*) echo "RECALL: PASS (value + file)" ;;
  *copper-otter-4471*) echo "RECALL: PARTIAL (value, not the file)" ;;
  *) echo "RECALL: FAIL" ;;
esac

# Same prefix, so it's served from the cache: this times decode at that depth.
"$JQ" --arg a "$ANSWER" '.messages += [{role:"assistant",content:$a},
    {role:"user",content:"Write a complete NixOS module for services.tidewatch: an enable option, beaconPhrase as above, and a systemd service running `tidewatch --phrase <beaconPhrase>`. Code only."}]
  | .max_tokens = 600 | del(.temperature)' "$REQ" > "$REQ.2"
echo "--- code decode at that depth ---"
ask "$REQ.2"
echo "log: $LOG"
