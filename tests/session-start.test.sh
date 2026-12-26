#!/usr/bin/env bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
run_hook() { bash "$HOOK" "$@" 2>&1 </dev/null; }
# Git Bash turns `ln -s` on a directory into a COPY, so brain-link is a distinct clone
# there; the test therefore points BRAIN_DIR at brain-link itself on every platform.
wire() { printf '@~/brain-link/CLAUDE.md\n' > "$HOME/.claude/CLAUDE.md"; ln -s "$SB/brain" "$HOME/brain-link" 2>/dev/null || cp -r "$SB/brain" "$HOME/brain-link"; export BRAIN_DIR="$HOME/brain-link"; }
retention() { printf '{ "cleanupPeriodDays": %s }\n' "$1" > "$HOME/.claude/settings.json"; }

t_setup; retention 3650
out=$(run_hook); assert_contains "$out" "brain: fresh" "fresh clone"
assert_contains "$out" "not wired: run /brain:setup" "unwired nudge"
assert_eq "$(printf '%s' "$out" | wc -l | tr -d ' ')" "0" "exactly one line"
t_teardown

t_setup; retention 3650; other_push 2
out=$(run_hook); assert_contains "$out" "pulled 2 new commit(s)" "pulled N"
t_teardown

t_setup; retention 3650; go_offline
out=$(run_hook); assert_contains "$out" "STALE" "offline is STALE"
t_teardown

t_setup; retention 3650; echo x > "$SB/brain/local.md"; git -C "$SB/brain" add -A; git -C "$SB/brain" commit -qm local; go_offline
out=$(run_hook); assert_contains "$out" "UNPUSHED writes waiting (1 on local main" "unpushed suffix"
assert_contains "$out" "run brain-write.sh sync" "sync hint has no tools/ prefix"
t_teardown

t_setup; retention 3650; wire
out=$(run_hook); assert_lacks "$out" "not wired" "wired via @~ line"
run_hook --check-wired >/dev/null; assert_rc $? 0 "--check-wired exit 0"
printf '@~/brain-link/CLAUDE.md\r\n' > "$HOME/.claude/CLAUDE.md"
run_hook --check-wired >/dev/null; assert_rc $? 0 "CRLF import line still wired"
t_teardown

t_setup; retention 3650
run_hook --check-wired >/dev/null; assert_rc $? 1 "--check-wired exit 1 when unwired"
if ! is_windows; then
  ln -s "$SB/brain/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  out=$(run_hook); assert_lacks "$out" "not wired" "wired via symlink"
  rm "$HOME/.claude/CLAUDE.md"; ln -s "$SB/other/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  out=$(run_hook --check-wired); assert_contains "$out" "symlink to" "foreign symlink reported"
fi
t_teardown

t_setup; rm -f "$HOME/.claude/settings.json"
out=$(run_hook); assert_contains "$out" "transcripts expire in 30d: run /brain:setup" "absent retention key"
retention 90;   out=$(run_hook); assert_contains "$out" "transcripts expire in 90d" "low retention"
retention 3650; out=$(run_hook); assert_lacks "$out" "transcripts expire" "retention ok"
t_teardown

t_setup; retention 3650
unset BRAIN_DIR
export CLAUDE_PLUGIN_OPTION_BRAIN_DIR="$SB/brain"; assert_eq "$(run_hook --resolve)" "$SB/brain" "resolve via plugin option"
unset CLAUDE_PLUGIN_OPTION_BRAIN_DIR
printf '{\n  "cleanupPeriodDays": 3650,\n  "pluginConfigs": { "brain@claude-brain-kit": { "options": { "brain_dir": "%s" } } }\n}\n' "$SB/brain" > "$HOME/.claude/settings.json"
assert_eq "$(run_hook --resolve)" "$SB/brain" "resolve via settings.json pluginConfigs"
retention 3650; mkdir -p "$HOME/claude-brain"; git -C "$HOME/claude-brain" init -q
assert_eq "$(run_hook --resolve)" "$HOME/claude-brain" "resolve via ~/claude-brain default"
rm -rf "$HOME/claude-brain"
out=$(run_hook); assert_contains "$out" "brain: no clone found" "no clone → one line, still exit 0"; run_hook >/dev/null; assert_rc $? 0 "status mode always exits 0"
run_hook --resolve >/dev/null; assert_rc $? 1 "--resolve exits 1 when none"
t_teardown

t_setup; retention 3650
# shellcheck disable=SC2088  # the literal ~ is what the script must expand
assert_eq "$(BRAIN_DIR='~/brain-tilde' bash -c 'mkdir -p ~/brain-tilde; git -C ~/brain-tilde init -q; bash "$0" --resolve' "$HOOK")" "$HOME/brain-tilde" "tilde expansion"
t_teardown

# pending-sync branch counts as unpushed
t_setup; retention 3650; git -C "$SB/brain" branch pending-sync/20260101T000000Z-1 >/dev/null
out=$(run_hook); assert_contains "$out" "1 pending-sync" "pending-sync branch counted"
t_teardown

# settings.json scrape: scoped to this plugin, survives garbage
t_setup; unset BRAIN_DIR
printf '{\n  "pluginConfigs": {\n    "other@x": { "options": { "brain_dir": "/wrong" } },\n    "brain@claude-brain-kit": { "options": { "brain_dir": "%s" } }\n  },\n  "cleanupPeriodDays": 3650\n}\n' "$SB/brain" > "$HOME/.claude/settings.json"
assert_eq "$(run_hook --resolve)" "$SB/brain" "brain_dir scoped to this plugin's key"
printf 'not json at all {{{ "brain_dir": ' > "$HOME/.claude/settings.json"
export BRAIN_DIR="$SB/brain"; out=$(run_hook); assert_contains "$out" "brain: fresh" "garbage settings.json still yields a status line"; run_hook >/dev/null; assert_rc $? 0 "garbage settings.json exits 0"
t_teardown

# concurrency: two hooks on one clone — a second session, or the legacy settings.json
# hook next to the plugin — must not report STALE; `git pull` did (interleaved FETCH_HEAD).
t_setup; retention 3650; other_push 2
out=$( (run_hook | sed 's/^/A /') & (run_hook | sed 's/^/B /') & wait )
assert_lacks "$out" "STALE" "two hooks at once: no false STALE"
assert_contains "$out" "pulled 2 new commit(s)" "two hooks at once: one of them pulled"
t_teardown

# lock races are retried once: a transient index.lock (fast-forward) and a transient ref lock (fetch)
t_setup; retention 3650; other_push 1
touch "$SB/brain/.git/index.lock"; (sleep 0.5; rm -f "$SB/brain/.git/index.lock") &
out=$(run_hook); assert_contains "$out" "pulled 1 new commit(s)" "transient index.lock: retry pulls"
wait
other_push 1; mkdir -p "$SB/brain/.git/refs/remotes/origin"
touch "$SB/brain/.git/refs/remotes/origin/main.lock"; (sleep 0.5; rm -f "$SB/brain/.git/refs/remotes/origin/main.lock") &
out=$(run_hook); assert_contains "$out" "pulled 1 new commit(s)" "transient ref lock: fetch retry pulls"
wait
t_teardown

# diverged (local commit + remote commit) is still reported, never merged
t_setup; retention 3650; echo y > "$SB/brain/mine.md"; git -C "$SB/brain" add -A; git -C "$SB/brain" commit -qm mine; other_push 1
out=$(run_hook); assert_contains "$out" "STALE" "diverged is STALE"
assert_eq "$(git -C "$SB/brain" rev-list --count HEAD)" "2" "diverged clone left untouched"
t_teardown

# missing remote-tracking ref → ladder still fast-forwards (no false STALE)
t_setup; retention 3650; other_push 1; git -C "$SB/brain" update-ref -d refs/remotes/origin/main
out=$(run_hook); assert_contains "$out" "pulled 1 new commit(s)" "missing origin/main ref recovers"
t_teardown

# detached HEAD → report-only: HEAD must not move
t_setup; retention 3650; other_push 1; git -C "$SB/brain" checkout -q --detach HEAD; h=$(git -C "$SB/brain" rev-parse HEAD)
out=$(run_hook); assert_contains "$out" "pull skipped" "detached HEAD skips ff"; assert_eq "$(git -C "$SB/brain" rev-parse HEAD)" "$h" "detached HEAD unchanged"
t_teardown

# paused rebase → report-only
t_setup; retention 3650; other_push 1; mkdir -p "$SB/brain/.git/rebase-merge"; h=$(git -C "$SB/brain" rev-parse HEAD)
out=$(run_hook); assert_contains "$out" "pull skipped" "rebase in progress skips ff"; assert_eq "$(git -C "$SB/brain" rev-parse HEAD)" "$h" "HEAD unchanged during rebase"
rm -rf "$SB/brain/.git/rebase-merge"; t_teardown

# non-upstream branch → report-only, local main untouched
t_setup; retention 3650; other_push 1; git -C "$SB/brain" checkout -q -b feature; m=$(git -C "$SB/brain" rev-parse main)
out=$(run_hook); assert_contains "$out" "pull skipped (clone on 'feature'" "feature branch skips ff"; assert_eq "$(git -C "$SB/brain" rev-parse main)" "$m" "main untouched"
t_teardown

# local branch named differently from its upstream still fast-forwards
t_setup; retention 3650; git -C "$SB/brain" checkout -q -b brain; git -C "$SB/brain" branch -q -u origin/main; other_push 1
out=$(run_hook); assert_contains "$out" "pulled 1 new commit(s)" "tracking branch with a different name fast-forwards"
t_teardown

# a clone-level core.sshCommand is honoured (deploy-key setups)
t_setup; retention 3650
printf '#!/usr/bin/env bash\necho marker > "%s/ssh-marker"\nexec ssh "$@"\n' "$SB" > "$SB/myssh"; chmod +x "$SB/myssh"
git -C "$SB/brain" config core.sshCommand "$SB/myssh"; git -C "$SB/brain" remote set-url origin "ssh://127.0.0.1:1/nonexistent.git"
run_hook >/dev/null; assert_eq "$([ -f "$SB/ssh-marker" ] && echo yes)" "yes" "core.sshCommand wrapper invoked"
t_teardown

# real-world settings.json layout: enabledPlugins block (with the plugin key) precedes pluginConfigs
t_setup; retention 3650; unset BRAIN_DIR
printf '{\n  "enabledPlugins": {\n    "brain@claude-brain-kit": true\n  },\n  "cleanupPeriodDays": 3650,\n  "pluginConfigs": {\n    "brain@claude-brain-kit": {\n      "options": {\n        "brain_dir": "%s"\n      }\n    }\n  }\n}\n' "$SB/brain" > "$HOME/.claude/settings.json"
assert_eq "$(run_hook --resolve)" "$SB/brain" "enabledPlugins-first layout resolves"
t_teardown

# oversized notes: notes the connector can write, past the warning size, are counted and the largest named
fill() { head -c "$1" /dev/zero | tr '\0' 'x' > "$2"; }
t_setup; retention 3650; mkdir -p "$SB/brain/projects" "$SB/brain/infrastructure/site" "$SB/brain/docs"
fill 300 "$SB/brain/projects/big.md"; fill 400 "$SB/brain/infrastructure/site/deep.md"; fill 500 "$SB/brain/TODO.md"
fill 900 "$SB/brain/docs/huge.md"; fill 900 "$SB/brain/projects/huge.txt"     # not connector-writable: ignored
out=$(BRAIN_NOTE_WARN_BYTES=200 run_hook)
assert_contains "$out" "size: 3 note(s) over 200 bytes (largest TODO.md, 500)" "oversized notes counted, largest named"
assert_contains "$out" "brain-remote refuses writes past 100000 characters" "says why it matters"
assert_lacks "$out" "huge" "docs/ and non-markdown files are not watched"
assert_eq "$(printf '%s' "$out" | wc -l | tr -d ' ')" "0" "still exactly one line"
out=$(BRAIN_NOTE_WARN_BYTES=450 run_hook); assert_contains "$out" "size: 1 note(s) over 450 bytes (largest TODO.md, 500)" "only the note past the limit"
out=$(BRAIN_NOTE_WARN_BYTES=500 run_hook); assert_lacks "$out" "size:" "a note exactly at the limit is quiet"
out=$(run_hook); assert_lacks "$out" "size:" "default limit: small notes are quiet"
fill 80000 "$SB/brain/projects/big.md"
out=$(run_hook); assert_lacks "$out" "size:" "default limit: 80000 bytes exactly is quiet"
fill 80001 "$SB/brain/projects/big.md"
out=$(run_hook); assert_contains "$out" "size: 1 note(s) over 80000 bytes (largest projects/big.md, 80001)" "default limit is 80000 bytes"
for bad in abc "" 99999999999999999999999; do
  out=$(BRAIN_NOTE_WARN_BYTES=$bad run_hook)
  assert_contains "$out" "size: 1 note(s) over 80000 bytes" "bad limit [$bad] falls back to the default"
  assert_eq "$(printf '%s' "$out" | wc -l | tr -d ' ')" "0" "bad limit [$bad]: still one line, no error text"
done
t_teardown

# every watched place is watched: the three root files and each of the ten folders
t_setup; retention 3650
for d in identity projects devices knowledge infrastructure designs ideas conventions pointers journal; do
  mkdir -p "$SB/brain/$d"; fill 300 "$SB/brain/$d/n.md"
  out=$(BRAIN_NOTE_WARN_BYTES=200 run_hook); assert_contains "$out" "(largest $d/n.md, 300)" "$d/ is watched"
  rm "$SB/brain/$d/n.md"
done
for f in INDEX.md CLAUDE.md TODO.md; do
  cp "$SB/brain/$f" "$SB/keep" 2>/dev/null || : > "$SB/keep"
  fill 300 "$SB/brain/$f"
  out=$(BRAIN_NOTE_WARN_BYTES=200 run_hook); assert_contains "$out" "(largest $f, 300)" "$f is watched"
  cp "$SB/keep" "$SB/brain/$f"
done
mkdir -p "$SB/brain/playbooks" "$SB/brain/archive"; fill 300 "$SB/brain/playbooks/n.md"; fill 300 "$SB/brain/archive/n.md"
out=$(BRAIN_NOTE_WARN_BYTES=200 run_hook); assert_lacks "$out" "size:" "folders the connector cannot write are not watched"
# a note that cannot be read is skipped without a second line (not on Windows, not as root)
if ! is_windows && [ "$(id -u)" -ne 0 ]; then
  mkdir -p "$SB/brain/projects"; fill 300 "$SB/brain/projects/locked.md"; chmod 000 "$SB/brain/projects/locked.md"
  out=$(BRAIN_NOTE_WARN_BYTES=200 run_hook)
  assert_eq "$(printf '%s' "$out" | wc -l | tr -d ' ')" "0" "unreadable note: still exactly one line"
  assert_lacks "$out" "denied" "unreadable note: no error text"
  chmod 600 "$SB/brain/projects/locked.md"
fi
t_teardown

# ---- no clone: one line that serves a connector-only session and a computer needing setup
t_setup; unset BRAIN_DIR
out=$(run_hook)
assert_contains "$out" "brain: no clone found" "no clone: still starts the same way"
assert_contains "$out" "call brain_index now" "no clone: tells a connector-only session how to load the brain"
assert_contains "$out" "run /brain:setup" "no clone: still tells a computer how to set up"
assert_eq "$(printf '%s' "$out" | wc -l | tr -d ' ')" "0" "no clone: exactly one line"
t_teardown

# ---- two installed copies: the first to claim a session's event prints, the second is silent
t_setup; retention 3650
ev() { printf '{"session_id":"%s","hook_event_name":"SessionStart"}' "$1" | bash "$HOOK" 2>&1; }
a=$(ev s-one); b=$(ev s-one)
assert_contains "$a" "brain: " "first copy prints the status line"
assert_eq "$b" "" "second copy in the same session is silent"
c=$(ev s-two); assert_contains "$c" "brain: " "another session is not silenced"
d=$(printf '{"hook_event_name":"SessionStart"}' | bash "$HOOK" 2>&1); e=$(printf '{"hook_event_name":"SessionStart"}' | bash "$HOOK" 2>&1)
assert_contains "$d" "brain: " "no session id: prints"; assert_contains "$e" "brain: " "no session id: never silenced"
f=$(printf '{"session_id":"../../x"}' | bash "$HOOK" 2>&1); assert_contains "$f" "brain: " "a session id with path characters is ignored"
stray=$(find "$HOME/.config/claude-brain/events" -mindepth 1 -maxdepth 1 ! -name 'session-start.s-*' | wc -l | tr -d ' ')
[ -e "$HOME/.config/x" ] || [ -e "$HOME/x" ] && stray=outside
assert_eq "$stray" "0" "and claims nothing for it, inside or outside the events folder"
# the same session's next event (after /clear) is its own: an old claim does not silence it
for old in "$HOME/.config/claude-brain/events"/session-start.s-one.*; do mv "$old" "$HOME/.config/claude-brain/events/session-start.s-one.1000"; done
g=$(ev s-one); assert_contains "$g" "brain: " "a later event in the same session prints again"
# a claim made two seconds ago by the other copy still counts; one made ten seconds ago does not
E="$HOME/.config/claude-brain/events"; mkdir "$E/session-start.s-four.$(( $(date +%s) - 2 ))"
j=$(ev s-four); assert_eq "$j" "" "a claim two seconds old silences this copy"
mkdir "$E/session-start.s-five.$(( $(date +%s) - 10 ))"
k=$(ev s-five); assert_contains "$k" "brain: " "a claim ten seconds old does not"
# old claims are cleared; a claims folder that cannot be written never silences the plugin
mkdir "$E/session-start.s-old.1"; touch -t 202001010000 "$E/session-start.s-old.1"
ev s-six >/dev/null; assert_eq "$(find "$E" -name 'session-start.s-old.1' | wc -l | tr -d ' ')" "0" "claims older than an hour are removed"
if ! is_windows && [ "$(id -u)" -ne 0 ]; then
  chmod 555 "$E"; l=$(ev s-seven); m=$(ev s-seven); chmod 755 "$E"
  assert_contains "$l" "brain: " "unwritable claims folder: still prints"; assert_contains "$m" "brain: " "unwritable claims folder: every copy prints"
fi
# closed stdin: one line, nothing on stderr
n=$(bash "$HOOK" 2>&1 <&-); assert_eq "$(printf '%s' "$n" | wc -l | tr -d ' ')" "0" "closed stdin: exactly one line, no error text"
# with no clone the second copy is silent too
unset BRAIN_DIR; h=$(ev s-three); i=$(ev s-three)
assert_contains "$h" "no clone found" "no clone, first copy prints"; assert_eq "$i" "" "no clone, second copy silent"
t_teardown

t_report
