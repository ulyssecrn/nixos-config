# Global instructions for every coding agent, from the private repo
# ulyssecrn/agents cloned to ~/.agents (the content can't live in this public
# repo). Out-of-store symlinks, so edits there apply on the next session with
# no rebuild, and a host without the clone just gets a dangling link:
#   git clone git@github.com:ulyssecrn/agents.git ~/.agents
{ config, ... }:

let
  ctx = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/AGENTS.md";
in
{
  home.file.".claude/CLAUDE.md".source = ctx;
  home.file.".codex/AGENTS.md".source = ctx;
  home.file.".pi/agent/AGENTS.md".source = ctx;
  xdg.configFile."opencode/AGENTS.md".source = ctx;
}
