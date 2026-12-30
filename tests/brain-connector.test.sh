#!/usr/bin/env bash
# brain-connector: speaks only where there is no clone and no brain plugin, and stays
# installable on a claude.ai account (no top-level bin/).
. "$(dirname "$0")/lib.sh"
C="$ROOT/plugins/brain-connector"
t_setup; unset BRAIN_DIR
S="$HOME/.claude/settings.json"

# run the command exactly as hooks.json gives it, against $1 = plugin root
cmd=$(sed -n 's/^ *"command": "\(.*\)",$/\1/p' "$C/hooks/hooks.json" | sed 's/\\"/"/g')
run() { printf '{"session_id":"s-one","source":"startup"}' | CLAUDE_PLUGIN_ROOT="$1" bash -c "$cmd"; }

assert_contains "$cmd" "run-hook.cmd" "hooks.json command was read"
before=$(find "$HOME" | sort)
out=$(run "$C" 2>&1); assert_rc $? 0 "no clone: exits 0"
assert_eq "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "1" "no clone: one line"
for w in brain_index brain_read conventions/claude-duet.md "bootloader: true" "ignore this line"; do
  assert_contains "$out" "$w" "no clone: the line names $w"
done
assert_eq "$(find "$HOME" | sort)" "$before" "writes nothing under HOME"

# an account copy that lost its executable bits still answers
cp -R "$C" "$SB/noexec"; chmod -x "$SB/noexec/hooks/session-start" "$SB/noexec/hooks/run-hook.cmd"
assert_eq "$(run "$SB/noexec" 2>/dev/null)" "$out" "works without executable bits"

# silent wherever the brain plugin does the job
assert_eq "$(BRAIN_DIR=/b run "$C" 2>&1)" "" "silent with BRAIN_DIR"
printf '{ "enabledPlugins": { "brain@claude-brain-kit": true } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "" "silent with the brain plugin installed"
printf '{ "pluginConfigs": { "brain@claude-brain-kit": { "options": { "brain_dir": "/b" } } } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "" "silent with brain_dir configured"
printf '{ "enabledPlugins": { "brain-remote@claude-brain-kit": true } }\n' > "$S"
assert_eq "$(run "$C" 2>&1)" "$out" "still speaks beside brain-remote, which registers the server and nothing else"
rm -f "$S"; mkdir "$HOME/claude-brain"
assert_eq "$(run "$C" 2>&1)" "" "silent with ~/claude-brain"

# claude.ai refuses a plugin with a top-level bin/
[ ! -e "$C/bin" ]; assert_rc $? 0 "no top-level bin/"
cmp -s "$C/hooks/run-hook.cmd" "$PLUGIN/hooks/run-hook.cmd"; assert_rc $? 0 "launcher identical to the brain plugin's"
assert_eq "$(sed -n 's/^  "version": "\(.*\)",$/\1/p' "$C/.claude-plugin/plugin.json")" \
  "$(sed -n '/"name": "brain-connector"/,/}/ s/.*"version": "\(.*\)".*/\1/p' "$ROOT/.claude-plugin/marketplace.json")" "manifest and marketplace versions agree"
t_report
