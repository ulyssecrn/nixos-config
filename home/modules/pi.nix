# pi (pi.dev), imported fleet-wide via home/profiles/base.nix next to
# opencode/claude-code/codex. Four backends:
#   - genghis llama.cpp: declared below in models.json.
#   - Claude Pro/Max, ChatGPT Plus/Pro, OpenRouter: built-in providers, so
#     nothing to declare. Run `/login` once per host and pick "Anthropic
#     (Claude Pro/Max)", "Sign in with ChatGPT" and OpenRouter. Credentials
#     go to ~/.pi/agent/auth.json (0600, never the store). On a headless
#     host, paste the redirect URL back when the OAuth callback can't
#     reach pi.
#
# mutableSettings: pi saves its own state to settings.json (Ctrl+S in
# /model and /thinking, `pi config`), so it has to stay writable. The keys
# set here get re-applied on every activation. Everything else pi writes
# is left alone.
#
# MCP isn't declared: /mcp writes enable/sign-in state back to
# ~/.pi/agent/mcp.json, so add servers imperatively, same as codex:
#   pi mcp add pcbparts --url https://pcbparts.dev/mcp
#   pi mcp add searxng --env SEARXNG_URL=http://searxng.corne.sh -- mcp-searxng
# (mcp-searxng is on PATH from opencode.nix; it's pi's only web search.)
{ config, lib, options, pkgs, ... }:

let
  genghisModel = "Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
  footer = pkgs.replaceVars ./pi-footer.ts {
    base16 = builtins.toJSON (import ../palette.nix);
  };
in
{
  # hannibal is on release-26.05 home-manager, which has no pi module (and its
  # nixpkgs ships pi 0.75). Skip it there instead of breaking its eval.
  config = lib.optionalAttrs (options.programs ? pi-coding-agent) {
    programs.pi-coding-agent = {
      enable = true;
      mutableSettings = true;

      models.providers.genghis = {
        name = "llama.cpp (genghis)";
        baseUrl = "http://genghis:8080/v1";
        api = "openai-completions";
        # llama.cpp ignores it, but pi hides a provider that has no credential.
        apiKey = "sk-no-key-needed";
        compat = {
          # The template takes enable_thinking + reasoning_effort through
          # chat_template_kwargs (hosts/genghis/configuration.nix).
          # "qwen-chat-template" sends only enable_thinking, so it would
          # leave effort at the server's default.
          thinkingFormat = "chat-template";
          chatTemplateKwargs = {
            enable_thinking."$var" = "thinking.enabled";
            reasoning_effort = { "$var" = "thinking.effort"; omitWhenOff = true; };
          };
        };
        models = [{
          id = genghisModel;
          name = "Qwen4 35B-A3B (genghis)";
          reasoning = true;
          # The template accepts only low/high/xhigh (plus off) and raises on
          # anything else, so medium is hidden rather than sent. pi treats any
          # level without a mapping as unsupported from xhigh up, so xhigh has
          # to be listed.
          thinkingLevelMap = {
            minimal = null;
            low = "low";
            medium = null;
            high = "high";
            xhigh = "xhigh";
            max = null;
          };
          input = [ "text" "image" ];
          # Same numbers as opencode.nix (see there for why): the server
          # allocates 294912, and 32K of output leaves room for thinking before
          # the answer.
          contextWindow = 283000;
          maxTokens = 32768;
        }];
      };

      settings = {
        defaultProvider = "genghis";
        defaultModel = genghisModel;
        defaultThinkingLevel = "high";
        hideThinkingBlock = true;
        # pi's default reserve is 16K, less than one 32K reply, so a reply
        # could overflow at the edge. Reserving the full output budget makes
        # it compact at ~250K, the same point opencode does.
        compaction.modelOverrides."genghis/${genghisModel}".reserveTokens = 32768;
        # The built-in llama.cpp extension (/llama) drives a llama.cpp
        # *router* (`llama serve` without -m). genghis runs a single-model
        # server, so /llama would only show a dead connection.
        extensions = [
          "-builtin:llama.cpp"
          # Same status line as claude-code (claude-statusline.pl), as a footer.
          "${footer}"
        ];
        enableInstallTelemetry = false;
        # Same skill set as claude-code (kistack, plus playwright on the hosts
        # that import it). Every value there is a directory store path.
        skills = lib.attrValues config.programs.claude-code.skills;
      };
    };

    # pi is updated through nix, so skip the pi.dev version check.
    home.sessionVariables.PI_SKIP_VERSION_CHECK = "1";
  };
}
