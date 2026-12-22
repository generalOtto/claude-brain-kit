#!/usr/bin/env bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
W() { bash "$WRITE" "$@"; }
origin_log() { git --git-dir="$SB/origin.git" log --format=%s main; }

# 1. open → detached worktree on the newest main
t_setup
wt=$(W open); assert_eq "$([ -d "$wt" ] && echo yes)" "yes" "open creates worktree"
assert_eq "$(git -C "$wt" rev-parse HEAD)" "$(git -C "$SB/brain" rev-parse origin/main)" "worktree at origin/main"
# 2. publish online → on origin, worktree gone, clone fast-forwarded
echo hi > "$wt/a.md"; W publish "$wt" "add a" 2>/dev/null
assert_contains "$(origin_log)" "add a" "published to origin"
assert_eq "$([ -d "$wt" ] || echo gone)" "gone" "worktree removed"
assert_eq "$(git -C "$SB/brain" rev-parse HEAD)" "$(git -C "$SB/brain" rev-parse origin/main)" "clone fast-forwarded"
t_teardown

# 3. lost push race → replayed with rebase, both commits land
t_setup
wt=$(W open); echo mine > "$wt/mine.md"; other_push 1
W publish "$wt" "mine" 2>/dev/null
assert_contains "$(origin_log)" "mine" "race: mine landed"; assert_contains "$(origin_log)" "other 1" "race: theirs kept"
t_teardown

# 4. offline + idle clone → lands on local main
t_setup
wt=$(W open); echo off > "$wt/off.md"; go_offline
msg=$(W publish "$wt" "offline write" 2>&1); assert_contains "$msg" "offline: saved to local main" "offline idle message"
assert_contains "$msg" "run 'brain-write.sh sync'" "sync hint uses bare name"
assert_eq "$(git -C "$SB/brain" rev-list --count origin/main..main)" "1" "local main ahead by 1"
# 5. sync when back online
go_online; out=$(W sync 2>&1); assert_contains "$out" "synced local main -> origin/main" "sync local main"
assert_contains "$(origin_log)" "offline write" "offline write reached origin"
t_teardown

# 6. offline + busy clone → parked on pending-sync/*, then synced
t_setup
wt=$(W open); echo p > "$wt/p.md"; go_offline; echo dirty > "$SB/brain/dirty.md"
msg=$(W publish "$wt" "parked" 2>&1); assert_contains "$msg" "parked on a pending-sync/" "offline busy message"
assert_eq "$(git -C "$SB/brain" for-each-ref 'refs/heads/pending-sync/*' | wc -l | tr -d ' ')" "1" "one pending branch"
rm "$SB/brain/dirty.md"; go_online; out=$(W sync 2>&1); assert_contains "$out" "synced pending-sync/" "pending branch synced"
assert_eq "$(git -C "$SB/brain" for-each-ref 'refs/heads/pending-sync/*' | wc -l | tr -d ' ')" "0" "pending branch deleted"
t_teardown

# 7. sync conflict → instructions, no crash
t_setup
wt=$(W open); echo A > "$wt/same.md"; go_offline; echo dirty > "$SB/brain/dirty.md"; W publish "$wt" "A" 2>/dev/null
echo B > "$SB/other/same.md"; git -C "$SB/other" add -A; git -C "$SB/other" commit -qm B; git -C "$SB/other" push -q origin main 2>/dev/null
rm "$SB/brain/dirty.md"; go_online; out=$(W sync 2>&1); rc=$?
assert_contains "$out" "conflict syncing pending-sync/" "conflict reported with instructions"; assert_rc $rc 0 "sync continues past a conflict"
t_teardown

# still offline
t_setup; go_offline; W sync >/dev/null 2>&1; assert_rc $? 1 "sync offline exits 1"; t_teardown

# resolution ladder + usage
t_setup; unset BRAIN_DIR
W open >/dev/null 2>&1; assert_rc $? 1 "no clone → exit 1"
export CLAUDE_PLUGIN_OPTION_BRAIN_DIR="$SB/brain"; wt=$(W open); assert_eq "$([ -d "$wt" ] && echo yes)" "yes" "resolve via plugin option"; W publish "$wt" "noop" 2>/dev/null
t_teardown
t_setup; W bogus >/dev/null 2>&1; assert_rc $? 2 "usage exit 2"; t_teardown

# resolution via settings.json pluginConfigs (this script's own copy of the ladder, under pipefail)
t_setup; unset BRAIN_DIR
printf '{\n  "pluginConfigs": {\n    "other@x": { "options": { "brain_dir": "/wrong" } },\n    "brain@claude-brain-kit": { "options": { "brain_dir": "%s" } }\n  }\n}\n' "$SB/brain" > "$HOME/.claude/settings.json"
wt=$(W open); assert_eq "$([ -d "$wt" ] && echo yes)" "yes" "resolve via settings.json"; W publish "$wt" "noop" 2>/dev/null
t_teardown

t_setup; BRAIN_DIR="$SB/nope" W open >/dev/null 2>&1; assert_rc $? 1 "missing dir exits 1"; t_teardown

# publish warns (stderr) when the commit leaves a connector-writable note over the size limit, and still publishes
fill() { head -c "$1" /dev/zero | tr '\0' 'x' > "$2"; }
t_setup
wt=$(W open); mkdir -p "$wt/projects" "$wt/docs"
fill 300 "$wt/projects/big.md"; fill 300 "$wt/docs/big.md"; echo ok > "$wt/projects/small.md"
err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "add big" 2>&1 >/dev/null)
assert_contains "$err" "projects/big.md is now 300 bytes" "publish names the oversized note"
assert_contains "$err" "brain-remote refuses writes past 100000 characters" "publish says why it matters"
assert_lacks "$err" "docs/big.md" "publish ignores paths the connector cannot write"
assert_lacks "$err" "small.md" "publish is quiet about small notes"
assert_contains "$(origin_log)" "add big" "an oversized note is still published"
wt=$(W open); echo more >> "$wt/projects/small.md"
err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "touch small" 2>&1 >/dev/null)
assert_lacks "$err" "big.md" "a write that does not touch the big note is quiet"
wt=$(W open); echo more >> "$wt/projects/big.md"
err=$(W publish "$wt" "grow big" 2>&1 >/dev/null)
assert_lacks "$err" "big.md" "default limit: a 300-byte note is quiet"
# the default is 80000 bytes, and a bad setting falls back to it
wt=$(W open); fill 80000 "$wt/projects/big.md"; err=$(W publish "$wt" "at the default" 2>&1 >/dev/null)
assert_lacks "$err" "big.md" "default limit: 80000 bytes exactly is quiet"
wt=$(W open); fill 80001 "$wt/projects/big.md"; err=$(W publish "$wt" "past the default" 2>&1 >/dev/null)
assert_contains "$err" "projects/big.md is now 80001 bytes" "default limit is 80000 bytes"
for bad in abc "" 99999999999999999999999; do
  wt=$(W open); echo "$bad." >> "$wt/projects/big.md"; err=$(BRAIN_NOTE_WARN_BYTES=$bad W publish "$wt" "bad limit" 2>&1 >/dev/null)
  assert_contains "$err" "projects/big.md is now" "bad limit [$bad] falls back to the default"
  assert_lacks "$err" "expected" "bad limit [$bad]: no error text"
done
# a worktree with nothing of ours in it says nothing about the commit it sits on
wt=$(W open); err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "nothing" 2>&1 >/dev/null); rc=$?
assert_rc $rc 0 "an unchanged worktree publishes cleanly"
assert_lacks "$err" "is now" "an unchanged worktree is quiet"
t_teardown

# every watched place is watched on publish: the three root files and each of the ten folders
t_setup
wt=$(W open)
for d in identity projects devices knowledge infrastructure designs ideas conventions pointers journal; do mkdir -p "$wt/$d/sub"; fill 300 "$wt/$d/sub/n.md"; done
for f in INDEX.md CLAUDE.md TODO.md; do fill 300 "$wt/$f"; done
mkdir -p "$wt/playbooks" "$wt/archive"; fill 300 "$wt/playbooks/n.md"; fill 300 "$wt/archive/n.md"; fill 300 "$wt/projects/n.txt"
err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "everywhere" 2>&1 >/dev/null)
for d in identity projects devices knowledge infrastructure designs ideas conventions pointers journal; do assert_contains "$err" "$d/sub/n.md is now 300 bytes" "publish watches $d/"; done
for f in INDEX.md CLAUDE.md TODO.md; do assert_contains "$err" "brain-write.sh: $f is now 300 bytes" "publish watches $f"; done
assert_lacks "$err" "playbooks/" "publish ignores playbooks/"; assert_lacks "$err" "archive/" "publish ignores archive/"; assert_lacks "$err" "n.txt" "publish ignores non-markdown"
assert_eq "$(printf '%s\n' "$err" | grep -c 'is now')" "13" "one warning per watched file"
# a file name git would quote is still named (not on Windows)
if ! is_windows; then
  wt=$(W open); fill 300 "$wt/projects/caf$(printf '\303\251').md"
  err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "accent" 2>&1 >/dev/null)
  assert_contains "$err" ".md is now 300 bytes" "a non-ASCII file name is still warned about"
fi
t_teardown

# a lost push race is measured after the rebase: my part is small, the merged note is not
t_setup
wt=$(W open); mkdir -p "$wt/projects"; printf 'l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\n' > "$wt/projects/m.md"; W publish "$wt" "base" 2>/dev/null
wt=$(W open)
git -C "$SB/other" pull --quiet origin main
xs() { head -c "$1" /dev/zero | tr '\0' 'x'; echo; }   # N x's and a newline on stdout (no /dev/stdout: Linux reopens and truncates it)
{ xs 150; cat "$SB/other/projects/m.md"; } > "$SB/m.tmp"; mv "$SB/m.tmp" "$SB/other/projects/m.md"
git -C "$SB/other" add -A; git -C "$SB/other" commit --quiet -m "other grows the top"; git -C "$SB/other" push --quiet origin main
xs 150 >> "$wt/projects/m.md"
err=$(BRAIN_NOTE_WARN_BYTES=200 W publish "$wt" "mine grows the bottom" 2>&1 >/dev/null)
assert_contains "$(origin_log)" "mine grows the bottom" "the lost race still publishes"
assert_contains "$err" "projects/m.md is now 329 bytes" "the merged size is what is warned about"
t_teardown

t_report
