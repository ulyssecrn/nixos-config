# claude-code-router (`ccr`) — local proxy that serves the Anthropic API to
# claude-code and forwards to OpenRouter. The nix-set claude-code model
# (claude-opus-5-5) is only a label here: ccr swaps it for Router.default, and
# the haiku-named side calls for Router.background. `/model provider,model`
# bypasses routing for the session.
#
# The key stays out of the store: ccr expands `$VAR` in config values from its
# own environment, which the service loads from an env file. Bootstrap:
#   ccr stop    # a hand-started instance holds :3456 and the pid file
#   mv ~/.claude-code-router/config.json{,.old}   # HM won't clobber a real file
#   install -m600 /dev/null ~/.claude-code-router/env
#   echo 'OPENROUTER_API_KEY=sk-or-...' > ~/.claude-code-router/env
#
# config.json is a read-only store symlink, so the web UI (`ccr ui`) can't save.
# Restart with `systemctl --user restart claude-code-router`, never `ccr
# restart`: that kills the unit's process and respawns a detached copy outside
# systemd.
{ lib, pkgs, ... }:

let
  json = pkgs.formats.json { };
  port = 3456;
  baseUrl = "http://127.0.0.1:${toString port}";

  # `/model <alias>` → provider + model id, via the custom router below. Aliases
  # are unversioned on purpose so a model bump doesn't change muscle memory.
  # Avoid Claude Code's own aliases (opus, sonnet, haiku, fable, default).
  # `/model openrouter,<any id>` still works for anything unlisted; ccr only
  # validates the provider. `vision` = accepts image input (OpenRouter's
  # input_modalities; genghis serves the Qwen projector). `effort` is what the
  # provider transformers below pin. ccr itself drops Claude Code's `/effort`;
  # it gets through two ways: `followsEffort` (OpenRouter models without their
  # own pin) has the claude-effort transformer copy it into reasoning.effort,
  # and `byEffort` maps a level to the alias the router swaps in (unlisted
  # levels keep the model itself).
  defaultEffort = { openrouter = "high"; genghis = "xhigh"; };
  models = lib.mapAttrs (_: m: let p = m.provider or "openrouter"; in
    { provider = p; effort = defaultEffort.${p}; followsEffort = p == "openrouter" && !(m ? effort); } // m) {
    glm            = { id = "z-ai/glm-5.3";                  name = "GLM 5.3"; };
    glm-flash      = { id = "z-ai/glm-5.3-flash";            name = "GLM 5.3 Flash";       vision = true; effort = "low"; };
    kimi           = { id = "moonshotai/kimi-k3";            name = "Kimi K3";             vision = true; };
    deepseek       = { id = "deepseek/deepseek-v4-pro-0813"; name = "DeepSeek V4 Pro"; };
    deepseek-flash = { id = "deepseek/deepseek-v4.1-flash";  name = "DeepSeek V4.1 Flash"; vision = true; };
    # OpenRouter lists no reasoning_effort for MiMo, only reasoning on/off.
    mimo           = { id = "xiaomi/mimo-v2.6-pro";          name = "MiMo V2.6 Pro";       vision = true; followsEffort = false; };
    # Unversioned aliases: whatever genghis serves. llama.cpp ignores the model
    # field (single model), so ids are free labels — which is what lets two
    # aliases carry different per-model transformer settings to one model.
    qwen = {
      provider = "genghis";
      id = "qwen4-35b-a3b";
      name = "Qwen4 35B-A3B (genghis)";
      vision = true;
      # The template knows only xhigh/high/low/off and raises on anything
      # else, so Claude Code's medium maps one step down to `high`, and
      # high/xhigh/max stay on xhigh.
      byEffort = { low = "qwen-low"; medium = "qwen-high"; };
    };
    qwen-high = {
      provider = "genghis";
      id = "qwen4-35b-a3b-high";
      name = "Qwen4 35B-A3B high (genghis)";
      vision = true;
      effort = "high";
    };
    qwen-low = {
      provider = "genghis";
      id = "qwen4-35b-a3b-low";
      name = "Qwen4 35B-A3B low (genghis)";
      vision = true;
      effort = "low";
    };
  };
  default = "glm";
  route = alias: "${models.${alias}.provider},${models.${alias}.id}";
  aliases = lib.mapAttrs (_: m: m.id) models;
  withByEffort = lib.filterAttrs (_: m: m ? byEffort) models;
  modelsFor = provider: lib.filter (m: m.provider == provider) (builtins.attrValues models);
  idsFor = provider: map (m: m.id) (modelsFor provider);
  # A per-model transformer entry is merged after the provider one, so it wins.
  effortOverrides = provider: mkUse: lib.listToAttrs (map
    (m: lib.nameValuePair m.id { use = [ (mkUse m.effort) ]; })
    (lib.filter (m: m.effort != defaultEffort.${provider}) (modelsFor provider)));

  # Runs before ccr's built-in routing; returning null falls through to it.
  #
  # Images are handled here, not by ccr's image agent: in ccr 2.0.0 the agent's
  # streaming path feeds raw bytes to a text SSE parser (`buffer += chunk` on a
  # Uint8Array), so every streamed image turn comes back empty. Instead: a model
  # that can see gets the image as-is; for a text-only target, the turn that
  # carries a new image goes to MiMo, and older images are swapped for a
  # placeholder so the text model can carry on from that answer.
  customRouter = pkgs.writeText "ccr-router.js" ''
    const routes = ${builtins.toJSON (lib.mapAttrs (alias: _: route alias) models)};
    const vision = new Set(${builtins.toJSON (map route (builtins.attrNames (lib.filterAttrs (_: m: m.vision or false) models)))});
    const imageRoute = ${builtins.toJSON (route "mimo")};
    const byEffort = ${builtins.toJSON (lib.mapAttrs' (alias: m: lib.nameValuePair (route alias) (lib.mapAttrs (_: route) m.byEffort)) withByEffort)};
    const placeholder = { type: "text", text: "[Image attached here. It was viewed and is described in the assistant reply that follows; treat that description as accurate.]" };
    const isImage = (b) => b?.type === "image";
    const hasImage = (msg) => Array.isArray(msg?.content) && msg.content.some((b) =>
      isImage(b) || (b?.type === "tool_result" && Array.isArray(b.content) && b.content.some(isImage)));
    const strip = (msg) => {
      if (!Array.isArray(msg.content)) return;
      msg.content = msg.content.map((b) => {
        if (isImage(b)) return placeholder;
        if (b?.type === "tool_result" && Array.isArray(b.content)) b.content = b.content.map((c) => isImage(c) ? placeholder : c);
        return b;
      });
    };
    module.exports = async (req, config) => {
      const model = req.body.model ?? "";
      // `/effort` arrives as output_config.effort (`high` when unset, from
      // effortLevel in settings.json).
      const aliased = routes[model] ?? null;
      const target = byEffort[aliased]?.[req.body.output_config?.effort] ?? aliased;
      const effective = target
        ?? (model.includes(",") ? model
        : model.includes("haiku") ? config.Router.background
        : config.Router.default);
      const messages = req.body.messages ?? [];
      if (vision.has(effective) || !messages.some(hasImage)) return target;
      // The current turn is everything after the last assistant message, not
      // the last message: Claude Code appends role "system" messages after the
      // user's (and after tool results).
      const turn = messages.slice(messages.findLastIndex((m) => m.role === "assistant") + 1);
      if (turn.some(hasImage)) return imageRoute;
      messages.forEach(strip);
      return target;
    };
  '';

  # ccr maps Claude Code's thinking to `reasoning.enabled = (type == "enabled")`,
  # so anything else (the Opus label, `/model` ids) arrives as reasoning off:
  # Kimi silently complies, GLM 5.3 400s. The transformer's options are merged
  # over the request body, forcing it back on. require_parameters keeps
  # OpenRouter off hosts that would silently drop tools/reasoning (some Kimi K3
  # endpoints serve no tools at all).
  openrouter = effort: [ "openrouter" {
    reasoning = { enabled = true; inherit effort; };
    provider.require_parameters = true;
  } ];

  # Claude Code's `/effort` level → OpenRouter's reasoning.effort.
  openrouterEffort = { low = "low"; medium = "medium"; high = "high"; xhigh = "xhigh"; max = "xhigh"; };

  # Runs after the openrouter transformer. ccr's Anthropic→OpenAI conversion
  # drops output_config, but every transformer is handed the original request.
  effortTransformer = pkgs.writeText "ccr-effort.js" ''
    const levels = ${builtins.toJSON openrouterEffort};
    const follows = new Set(${builtins.toJSON (map (m: m.id) (lib.filter (m: m.followsEffort) (builtins.attrValues models)))});
    module.exports = class {
      name = "claude-effort";
      async transformRequestIn(request, provider, context) {
        const effort = levels[context?.req?.body?.output_config?.effort];
        // A fresh object: `reasoning` is the openrouter transformer's own
        // options object, shared by every request.
        if (effort && follows.has(request.model)) request.reasoning = { ...request.reasoning, effort };
        return request;
      }
    };
  '';

  configFile = json.generate "ccr-config.json" {
    # No APIKEY: with providers configured and no key, ccr forces the bind to
    # 127.0.0.1 regardless of HOST.
    HOST = "127.0.0.1";
    PORT = port;
    API_TIMEOUT_MS = 600000;
    LOG = false;

    transformers = [ { path = "${effortTransformer}"; } ];

    Providers = [{
      name = "openrouter";
      api_base_url = "https://openrouter.ai/api/v1/chat/completions";
      api_key = "$OPENROUTER_API_KEY";
      models = idsFor "openrouter";
      transformer = { use = [ (openrouter defaultEffort.openrouter) "claude-effort" ]; }
        // effortOverrides "openrouter" openrouter;
    } {
      name = "genghis";
      api_base_url = "http://genghis:8080/v1/chat/completions";
      api_key = "none";
      models = idsFor "genghis";
      # Effort is pinned per alias rather than left to the server default
      # (the template's `high`, see hosts/genghis/configuration.nix).
      # customparams deep-merges, and the per-model entry runs last, so
      # qwen-high's effort wins. Claude Code's cache_control markers mean
      # nothing to llama.cpp.
      transformer = {
        use = [
          "cleancache"
          [ "customparams" { chat_template_kwargs = { enable_thinking = true; reasoning_effort = defaultEffort.genghis; }; } ]
        ];
      } // effortOverrides "genghis" (e: [ "customparams" { chat_template_kwargs.reasoning_effort = e; } ]);
    }];

    # Empty slots fall back to default. longContext is unset on purpose: it
    # escalates by size, and the default is already the ~1M end of the range.
    Router = {
      default = route default;
      background = route "glm-flash";
    };
    CUSTOM_ROUTER_PATH = "${customRouter}";
  };

  mcpConfig = json.generate "ccr-mcp.json" {
    mcpServers.searxng = {
      command = "${pkgs.mcp-searxng}/bin/mcp-searxng";
      env.SEARXNG_URL = "http://searxng.corne.sh";
    };
  };

  # The system prompt still names WebSearch in places; without this, weaker
  # models answer from memory rather than reach for an unfamiliar MCP tool.
  searchHint = "The built-in WebSearch tool is unavailable in this session. For anything current or outside your training data, search with the searxng MCP tools (searxng_web_search, then web_url_read to read a result) instead of answering from memory.";

  # Sets the env `ccr activate` prints instead of going through `ccr code`,
  # which re-parses argv with minimist and drops positional args (the prompt).
  # Built-in WebSearch runs server-side at Anthropic, so it's swapped for
  # SearXNG over MCP. Our flags go after "$@": both are variadic and would
  # swallow a trailing prompt. CLAUDE_CODE_AUTO_COMPACT_WINDOW is needed
  # because Claude Code sizes auto-compact from the model it thinks it's
  # running (Opus), not the routed one. Auto mode's server-side classifier runs
  # inside Anthropic's API, which nothing behind ccr is, so it can never work
  # here; CLAUDE_CODE_AUTO_MODE_SERVER=0 skips asking for it, which otherwise
  # holds the first checked action behind an "isn't eligible" notice.
  launcher = name: env: pkgs.writeShellScriptBin name ''
    export ANTHROPIC_BASE_URL=${baseUrl}
    export ANTHROPIC_AUTH_TOKEN=ccr
    export NO_PROXY=127.0.0.1
    export DISABLE_TELEMETRY=true DISABLE_COST_WARNINGS=true API_TIMEOUT_MS=600000
    export CLAUDE_CODE_AUTO_MODE_SERVER=0
    ${lib.concatLines (lib.mapAttrsToList (k: v: "export ${k}=${toString v}") env)}
    exec claude "$@" --mcp-config ${mcpConfig} --disallowedTools WebSearch \
      --append-system-prompt ${lib.escapeShellArg searchHint}
  '';

  clr = launcher "clr" { CLAUDE_CODE_AUTO_COMPACT_WINDOW = 1000000; };

  # Everything on genghis, side calls and subagents included: they arrive as
  # the tier aliases (haiku for titles/Explore, sonnet/opus for some agents),
  # which ccr would otherwise send to OpenRouter. 185K matches opencode's and
  # LibreChat's cap for the same server: -c 196608 (see
  # hosts/genghis/configuration.nix).
  clg = launcher "clg" ({
    ANTHROPIC_MODEL = "qwen";
    CLAUDE_CODE_AUTO_COMPACT_WINDOW = 185000;
    # Titles and Explore are small, frequent calls: xhigh would stall them.
    ANTHROPIC_DEFAULT_HAIKU_MODEL = "qwen-high";
  } // lib.genAttrs
    (map (tier: "ANTHROPIC_DEFAULT_${tier}_MODEL") [ "FABLE" "OPUS" "SONNET" ])
    (_: "qwen"));
in
{
  home.packages = [ pkgs.claude-code-router clr clg ];

  home.file.".claude-code-router/config.json".source = configFile;

  # Read by claude-statusline.pl. Claude Code only knows the model it asked for
  # (the nix-set Opus), so the statusline needs the routed default and labels.
  home.file.".claude-code-router/statusline.json".source = json.generate "ccr-statusline.json" {
    inherit baseUrl aliases;
    default = models.${default}.id;
    names = lib.mapAttrs' (_: m: lib.nameValuePair m.id m.name) models;
    efforts = lib.mapAttrs' (_: m: lib.nameValuePair m.id m.effort) models;
    # Model id → Claude Code `/effort` level → the effort that request gets.
    effortFor = lib.mapAttrs' (_: m: lib.nameValuePair m.id openrouterEffort)
        (lib.filterAttrs (_: m: m.followsEffort) models)
      // lib.mapAttrs' (_: m: lib.nameValuePair m.id (lib.mapAttrs (_: alias: models.${alias}.effort) m.byEffort))
        withByEffort;
  };

  systemd.user.services.claude-code-router = {
    Unit = {
      Description = "claude-code-router";
      X-Restart-Triggers = [ "${configFile}" ];
    };
    Service = {
      EnvironmentFile = "%h/.claude-code-router/env";
      # `ccr start` exits 0 without serving if the pid file names a live
      # process, and a stale pid from the last boot can collide.
      ExecStartPre = "${pkgs.coreutils}/bin/rm -f %h/.claude-code-router/.claude-code-router.pid";
      ExecStart = "${pkgs.claude-code-router}/bin/ccr start";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
