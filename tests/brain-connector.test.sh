#!/usr/bin/env bash
# brain-connector: speaks only where there is no clone and no brain plugin, and stays
# installable on a claude.ai account (no top-level bin/).
. "$(dirname "$0")/lib.sh"
C="$ROOT/plugins/brain-connector"
t_setup; unset BRAIN_DIR CLAUDE_CONFIG_DIR
S="$HOME/.claude/settings.json"
export CLAUDE_PROJECT_DIR="$SB/project"; mkdir -p "$CLAUDE_PROJECT_DIR/.claude"   # never the caller's folder

# run the command exactly as hooks.json gives it, against $1 = plugin root, in the shell the
# hooks docs name for macOS and Linux
cmd=$(sed -n 's/^ *"command": "\(.*\)",$/\1/p' "$C/hooks/hooks.json" | sed 's/\\"/"/g')
run() { printf '{"session_id":"s-one","source":"startup"}' | CLAUDE_PLUGIN_ROOT="$1" sh -c "$cmd"; }

assert_contains "$cmd" "run-hook.cmd" "hooks.json command was read"
assert_eq "$(grep -cE '^    "[A-Za-z]+": \[$' "$C/hooks/hooks.json") $(grep -c '^    "SessionStart": \[$' "$C/hooks/hooks.json")" "1 1" "SessionStart is the only event"
assert_contains "$(cat "$C/hooks/hooks.json")" '"matcher": "startup|clear|compact"' "new, cleared and compacted sessions, not resumed ones"
before=$(find "$HOME" | sort)
out=$(run "$C" 2>&1); assert_rc $? 0 "no clone: exits 0"
assert_eq "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "1" "no clone: one line"
for w in brain_index brain_read conventions/claude-duet.md "bootloader: true" "ignore this line"; do
  assert_contains "$out" "$w" "no clone: the line names $w"
done
assert_eq "$(find "$HOME" | sort)" "$before" "writes nothing under HOME"

# an account copy that lost its executable bits still answers, also under a path with a space
cp -R "$C" "$SB/no exec"
assert_eq "$(run "$SB/no exec" 2>&1)" "$out" "works under a path with a space"
chmod -x "$SB/no exec/hooks/session-start" "$SB/no exec/hooks/run-hook.cmd"
assert_eq "$(run "$SB/no exec" 2>/dev/null)" "$out" "works without executable bits"

# silent wherever the brain plugin does the job
assert_eq "$(BRAIN_DIR=/b run "$C" 2>&1)" "" "silent with BRAIN_DIR"
printf '{ "enabledPlugins": { "brain@claude-brain-kit": true } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "" "silent with the brain plugin installed"
printf '{ "pluginConfigs": { "brain@claude-brain-kit": { "options": { "brain_dir": "/b" } } } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "" "silent with brain_dir configured"
printf '{ "enabledPlugins": { "brain-remote@claude-brain-kit": true } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "$out" "still speaks beside brain-remote, which registers the server and nothing else"
rm -f "$S"
mention='{ "enabledPlugins": { "brain@claude-brain-kit": true } }'
for f in "$CLAUDE_PROJECT_DIR/.claude/settings.json" "$CLAUDE_PROJECT_DIR/.claude/settings.local.json"; do
  printf '%s\n' "$mention" > "$f"; assert_eq "$(run "$C" 2>&1)" "" "silent with the brain plugin in ${f##*/} of the project"; rm -f "$f"
done
mkdir -p "$SB/config/plugins"
for f in "$SB/config/settings.json" "$SB/config/plugins/installed_plugins.json"; do
  printf '%s\n' "$mention" > "$f"; assert_eq "$(CLAUDE_CONFIG_DIR="$SB/config" run "$C" 2>&1)" "" "silent with the brain plugin in ${f##*/} under CLAUDE_CONFIG_DIR"; rm -f "$f"
done
mkdir -p "$SB/web/repo/identity"; : > "$SB/web/repo/INDEX.md"
assert_eq "$(CLAUDE_PROJECT_DIR="$SB/web/repo" run "$C" 2>&1)" "" "silent when the project is a brain"
assert_eq "$(CLAUDE_PROJECT_DIR="$SB/web" run "$C" 2>&1)" "" "silent when the project folder holds a brain"
assert_eq "$(run "$C" 2>&1)" "$out" "speaks again once every sign is gone"
mkdir "$HOME/claude-brain"
assert_eq "$(run "$C" 2>&1)" "" "silent with ~/claude-brain"

# claude.ai refuses a plugin with a top-level bin/
assert_eq "$(find "$C" -maxdepth 1 -name bin)" "" "no top-level bin/"
cmp -s "$C/hooks/run-hook.cmd" "$PLUGIN/hooks/run-hook.cmd"; assert_rc $? 0 "launcher identical to the brain plugin's"
assert_eq "$(sed -n 's/^  "version": "\(.*\)",$/\1/p' "$C/.claude-plugin/plugin.json")" \
  "$(sed -n '/"name": "brain-connector"/,/}/ s/.*"version": "\(.*\)".*/\1/p' "$ROOT/.claude-plugin/marketplace.json")" "manifest and marketplace versions agree"
t_report
