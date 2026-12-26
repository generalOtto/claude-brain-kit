# brain plugin — changelog

## 1.6.0 — 2026-12-27
The plugin assumed a local clone of the brain. Installed where there is none and the brain is
reachable only through the brain-remote connector (a plugin synced from the claude.ai account
into Claude Duet or a cloud session), its session-start line said only "no clone found".

- **Session start without a clone** now prints one line that serves both cases: a
  connector-only session is told to call `brain_index`, follow the bootloader it returns and
  read `conventions/claude-duet.md` if the catalog lists it, and that no hook checks the
  journal there; a computer that needs setup is still told to run `/brain:setup`. The hook
  cannot tell the two apart and cannot call the connector itself.
- **One copy per event.** The same plugin can be installed twice on one machine (from the
  marketplace and synced from the account). Both copies get every hook event, so the status
  line would print twice and the journal guard would block twice. The first copy to claim a
  session's event handles it; the other is silent. A claim is an empty folder under
  `~/.config/claude-brain/events`, removed after an hour. With no session id in the hook's
  input nothing is claimed and the hooks run as before. Which copy wins is not chosen: with
  two different versions installed, either may answer. A claims folder that cannot be
  written silences nothing. Known edges: a second event of the same session within three
  seconds is taken for the other copy's (one status line or one journal block is skipped,
  the next one comes as usual), and a copy older than 1.6.0 claims nothing, so it always
  answers beside a newer one.
- Not tested where it matters: whether Claude Duet runs an account plugin's hooks at all.
- Tests: `tests/session-start.test.sh` and `tests/journal-guard.test.sh` gain the cases.

## 1.5.0 — 2026-12-22
A note can grow past what the brain-remote connector accepts without anyone noticing.
The connector reads a note only up to 100,000 characters and refuses any write that would
leave one larger; Claude Code has no such limit. The notes that get there first are a
long-running project note and the to-do list. Once a note is past the limit, a write to it
from claude.ai, voice or phone is refused unless it brings the note back under, and the
refusal shows only in the session that tries, so it can go unnoticed for weeks.
- **Session start** adds `size: N note(s) over 80000 bytes (largest <path>, <bytes>) — …`
  to the status line when a note the connector can write (the ten note folders and
  `TODO.md`), or a file `brain_index` returns (`INDEX.md`, `CLAUDE.md`), is over the
  warning size. Local file sizes only: no git, no network, no note content.
- **`brain-write.sh publish`** prints the same warning on stderr, naming each such file in
  the commit, at the moment the write is made. The publish goes ahead. After a lost push
  race the size is that of the merged note; a worktree with nothing to commit says nothing.
- The size is in bytes, which are never fewer than the characters the connector counts, so
  the warning can only come early. `BRAIN_NOTE_WARN_BYTES` changes it (default 80000).
- Tests: `tests/session-start.test.sh` and `tests/brain-write.test.sh` gain the cases
  (counting, the largest note, every watched folder and root file, unwatched paths, the
  default, a bad setting, an unreadable note, a lost push race). `tests/lib.sh` unsets
  `BRAIN_NOTE_WARN_BYTES` so a value in the caller's environment cannot change a result.

## 1.4.1 — 2026-11-03
Shipping 1.4.0 raised the obvious question: will the devices pick it up by themselves? No.
Claude Code self-updates a plugin only when its marketplace's auto-update is on, and an
`owner/repo` marketplace — this one, for every brain — starts off; nothing said so, and
`claude plugin update` is a per-device, per-plugin chore. (The template-update check from
1.4.0 is a different thing: it watches the kit *repo* for protocol changes, and a brain the
kit was extracted from keeps it `repo off`.)
- **`brain-plugin-autoupdate`** (new, on PATH): `status` reads the marketplace's entry in
  `~/.claude/plugins/known_marketplaces.json` (`on` / `off` / `not-registered`); `on` sets
  `"autoUpdate": true` there — the same field the `/plugin` → Marketplaces toggle writes —
  through python or jq, touching nothing else in the file, and exits 2 with the manual
  toggle when neither is available. The marketplace defaults to the one this plugin was
  installed from, read from the script's own path under `plugins/cache/`.
- **`/brain:setup`** step 9 runs it, so a freshly bootstrapped device gets updates from its
  first session on. The **session-start line** adds `plugin auto-update is off for this
  marketplace: run /brain:setup` on a device where it isn't — silent when the marketplace
  can't be told (a dev checkout) or the entry isn't there.
- `docs/maintenance.md` § Keeping the plugin current says when updates actually land:
  interactive sessions after the first message, random delay up to ten minutes; a headless
  `claude -p` (the keepalive) never triggers one.

`tests/brain-plugin-autoupdate.test.sh`: no marketplace deducible, not registered, off behind
a nested `source` block, `on` changes only that entry and leaves valid JSON, idempotent, and
the hook nudges when off and stays silent when on or unknown.

## 1.4.0 — 2026-11-02
A brain is a copy of the kit made with "Use this template", so nothing the kit learned
after that day ever reached it: not the protocol fixes in `CLAUDE.md` and `conventions/`,
not the docs a new device reads to onboard itself, not the plugin's own tests. The plugin
installed from the marketplace moved on; the brain's copy stood still, and nothing said so.
- **Daily update check.** Once a calendar day the session-start hook asks the template
  repo for its `main` commit (`git ls-remote`: one round trip, no fetch, nothing written
  to the clone) and compares it with the kit commit this brain was last reviewed at. When
  the template moved, the status line ends with `kit: template updates available (<sha>)
  — offer /brain:update to review and pull them`, and Claude asks before touching
  anything. The day's answer is cached in `~/.config/claude-brain/kit-update-check`;
  offline sessions skip the probe. The first session on a device says once that the check
  is on. Brains that never ran `/brain:update` are compared with the first kit commit the
  device saw, so the line fires on the kit's next change.
- **`/brain:update`** (new skill) shows what changed — the kit commits and the CHANGELOG
  entries since the base, every path tagged `kit` (plugin source, tests, docs, CI: taken
  over) or `yours` (bootloader, conventions, notes: merged three-way into your version) —
  and pulls what you agree to through the worktree flow, one commit on `main`. It then
  runs `claude plugin update brain@claude-brain-kit` when the installed plugin is behind.
  A "no" still records the review, so the daily line goes quiet.
- **`brain-kit-update`** (new, on PATH) does the mechanics: `status`, `log`, `files`,
  `apply <wt> <paths…>`, `mark <wt>`. The kit is fetched as the `kit` remote of the brain
  clone; `apply` pipes `git diff base..kit/main -- <paths>` into `git apply --3way`, so a
  file you also edited merges, and a real collision leaves conflict markers plus an
  unmerged index entry — `apply` exits 1 and names the file, so markers never get
  committed by `brain-write.sh publish`.
- **`.kit-upstream`** (new, repo root) records the template URL and the kit commit last
  reviewed — versioned, so one device's review silences every device's line. A brain
  created before this file existed gets the public kit URL by default and its base
  inferred from its first commit's date (the kit commit current when the template was
  used); a brain older than the kit has no base and can only take kit-owned paths
  outright — and only the files the kit actually has there: a file that exists only in
  that brain under `docs/` or `tools/` is listed `yours` and never removed. `repo off`
  disables the check (the right setting for a brain the kit was extracted *from*); a
  brain running its own fork of the plugin points `repo` at that fork.
- **Bootloader and docs catch up with the hooks.** The template's `CLAUDE.md` now says
  what the Stop hook has enforced since 1.2.0 — every day with brain writes gets a journal
  entry — instead of "consider one"; its recall protocol gains context hygiene (bulk reads
  in a subagent, `brain_edit`/`brain_append` over whole-file writes, shell output trimmed
  at the source) and `brain_index` with `bootloader: false` from Claude Code; connector
  surfaces are told to load a tool's schema before its first call. Three starter
  conventions ship with it: `context-hygiene`, `evidence-before-claims`,
  `persist-when-blocked`. The `md-credential-label-value` allowlist now targets the
  match, not the line — a line-scoped allowlist exempted every rule on any line that
  merely contained a pointer phrase, so a real token beside a pointer went unflagged.

`tests/kit-update.test.sh` drives both against a sandbox kit (dated commits make the
brain either younger or older than the kit): the one-time nudge, the cached probe, the
alert that persists until reviewed, a recorded review silencing the hook, off/offline/
unreachable staying silent, the derived base, a three-way merge of a personalized
convention, a real conflict, and the no-base path.

## 1.3.6 — 2026-10-20
The macOS keepalive had the same flaw 1.3.5 fixed on Linux. Its LaunchAgent set no
PATH, so the keepalive script ran with launchd's default `/usr/bin:/bin:/usr/sbin:/sbin`,
which has none of `~/.local/bin` (the native Claude Code installer),
`/opt/homebrew/bin` (Homebrew) or `/usr/local/bin` (Intel Homebrew, global npm). With `claude` in any of them, every scheduled run would
log `keepalive: claude CLI not found on PATH` and the OAuth login would lapse anyway.
This was worked out from launchd's documented default PATH and the plist the installer
wrote. Nobody has yet seen it in a log on a Mac. Every version since 1.1.0 wrote that
plist.
- The installer now finds `claude` at install time and writes
  `<key>EnvironmentVariables</key><dict><key>PATH</key><string>…</string></dict>` into
  the plist. The value is `claude`'s directory, then `/usr/local/bin:/opt/homebrew/bin`
  and launchd's default. As on Linux, it adds `node`'s directory when `claude` is a
  script (an npm install). The value is XML-escaped, and so are the script and log
  paths, so a `claude` directory or home directory containing `&`, `<` or `>` still
  gives a valid plist.
- No `claude` on PATH at install time: the installer says so, exits 1 and installs
  nothing, the same as on Linux.
- **Already installed?** Re-run `brain-keepalive-install` after updating. It rewrites
  the plist and bootstraps the agent again.
  `launchctl kickstart gui/$(id -u)/com.claude-brain.keepalive` runs it once now. Then
  check `~/.config/claude-brain/claude-keepalive.log`.
- `/brain:setup`'s keepalive step mentions macOS as well as Linux where the installer can
  exit 1.
- Linux and Windows behave as before. The Linux service's PATH comes from the same
  helper and is unchanged.

`tests/brain-keepalive-install.test.sh` now runs the macOS branch on every platform
under a fake `uname`, so the Linux CI covers it. The tests read the plist with `plutil`
or Python's `plistlib`, check that it parses, and run the keepalive script with exactly
the agent's PATH in an empty environment. On 1.3.5 that run logs "not found", the
`EnvironmentVariables` key is missing, and the installer installs without `claude`.

## 1.3.5 — 2026-10-19
The Linux keepalive never reached `claude`. `brain-keepalive-install` wrote its
`systemd --user` service with no PATH of its own, and the user manager's PATH has no
`~/.local/bin` — where the native Claude Code installer puts `claude` — so every
scheduled run logged `keepalive: claude CLI not found on PATH` and the OAuth login was
left to lapse anyway. Every version since the keepalive arrived in 1.1.0 did this on
Linux whenever `claude` lived outside the system directories, as the native
installer's `~/.local/bin` does.
- The installer now finds `claude` at install time and writes
  `Environment="PATH=<its directory>:/usr/local/bin:/usr/bin:/bin"` into the service.
  The directory, not the resolved binary: the native installer's `~/.local/bin/claude`
  is a symlink it repoints on every update. The value is quoted, with `%` doubled, so
  a directory with a space or a `%` survives systemd's parsing. When `claude` is a
  script (an npm install), `node`'s directory is added too, since a version manager
  may keep it outside the system directories.
- No `claude` on PATH at install time: the installer says so, exits 1 and installs
  nothing, instead of a timer that can only log failures.
- **Already installed?** Re-run `brain-keepalive-install` after updating — it rewrites
  the service. Delete any hand-made drop-in that sets PATH: a drop-in is applied after
  the unit, so it would override the new line.
- `/brain:setup` relays the installer's message and skips its OK check when the
  installer exits 1.
- macOS and Windows are unchanged.

`tests/brain-keepalive-install.test.sh` puts a `claude` in the sandbox's
`~/.local/bin` and runs the keepalive script with exactly the service's PATH in an
empty environment, as systemd does; on 1.3.4 that run logs "not found".

## 1.3.4 — 2026-10-13
The session-start hook's profile-consolidation nudge (`profile: N unconsolidated
evidence entries`) only counted evidence-log lines written as `- YYYY-MM-DD …`. A line
with the date in bold — `- **YYYY-MM-DD** — …`, which is how the capture loop tends to
write them — was silently skipped, so a log holding only bold-dated entries never
nudged: six such entries appended on 2026-10-07 went unreported until the pass was
run by hand.
- The date extraction now accepts an optional `**` in front of the date. Nothing else
  about the trigger changes — plain-dated lines count exactly as before.
- `tests/profile-trigger.test.sh` gains a mixed plain/bold case that fails on the old
  hook (counts 1) and passes on the new one (counts 3).

## 1.3.3 — 2026-10-03
`brain-secret` on Windows when `jq` is the parser (it is only used when no Python 3.6+
runs).
- A native Windows `jq.exe` run from Git Bash writes CRLF for every newline, so
  `brain-secret get` put a CR in front of each line break inside a multi-line value
  and `brain-secret list` lines ended in CR. `brain-secret` now checks how `jq` writes
  a newline and runs it with `-b` when that is what keeps the newline a plain LF.
- A native Windows `jq.exe` older than 1.7 has no `-b` and cannot return a multi-line
  value unchanged. It is no longer used at all: `brain-secret` stops with its "no
  working JSON parser" message — for `list` and single-line values too, which used
  to work — instead of handing back an altered value. Install jq 1.7 or newer, or a
  Python 3.6+.
- Linux and macOS are unchanged — `jq` already writes plain LF there and keeps being
  run without `-b` (jq 1.5 and 1.6 would reject it).

Found by running the `jq` path on Windows for the first time; where `jq` is installed
the tests now drive it on every platform through a stand-in `jq` that writes CRLF.

## 1.3.2 — 2026-10-03
`brain-secret` printed its Bitwarden access token when run under xtrace — `bash -x
brain-secret …`, or an xtrace inherited through an exported `SHELLOPTS` — because bash
traces the command-scoped assignment that hands the token to `bws`
(`+ BWS_ACCESS_TOKEN=…` on stderr). Every version since 1.1.0 did this. The script now
turns tracing off (`set +x`) as its first command, before anything reads the token
file; the test suite pins it on both routes with a canary token.
- **Were you exposed?** Only if `brain-secret` ever ran traced and that output went
  somewhere: terminal scrollback, a log, a Claude transcript. From 1.1.1 on, secret
  values were never part of the trace (they travel through pipes, not command lines);
  1.1.0 traced every value as well. Either way the token reads every secret its
  machine account can reach — revoke it and issue a new one, and if anyone else could
  have seen the trace, rotate those secrets too.
- **What the script cannot fix:** a caller that itself runs under `set -x` traces
  whatever it captures with `$(brain-secret get NAME)` and every command it then hands
  the value to. Keep xtrace off around the capture and every use of the value.

Also corrects the 1.3.1 notes below: where to re-run the keepalive installer.

## 1.3.1 — 2026-10-03
Windows (Git for Windows) fixes.
- `brain-keepalive-install` printed a `schtasks` command that ran a bare `bash`; from
  a scheduled task that is usually WSL's launcher, not Git Bash, so the keepalive
  never ran. It now writes `~/.config/claude-brain/claude-keepalive.cmd`, which calls
  Git Bash by full path, and the printed command points `/TR` at that wrapper
  (quoted for `schtasks` when the path has a space). `--uninstall` removes the
  wrapper too. **If you registered the task with an earlier version:** re-run
  `/brain:setup` (or ask Claude to run `brain-keepalive-install` — it is on PATH only
  inside Claude Code, not in your own terminal) and run the `schtasks` command it
  prints again — `/F` replaces the old task.
- The keepalive script runs `claude -p … < /dev/null`: with no stdin under a scheduler
  the CLI waited 3s and logged a warning on every run. Re-run `/brain:setup` (or ask
  Claude to run `brain-keepalive-install`) to pick this up (all platforms).
- `brain-secret` chose `python3` because it was on PATH; on Windows that can be the
  Microsoft Store alias, which only prints "Python was not found". It now runs each
  candidate (`python3`, `python`, `py -3`) and takes the first Python 3.6+ that
  works, then `jq`, and says plainly when none does.
- `brain-secret` under a native Windows python turned every newline in a value into
  CRLF and ended `list` lines with CR; values and lists are now written as bytes.
- `brain-secret get` missed a key that starts with `/` on Windows: Git Bash rewrote
  the argument into a Windows path before the parser saw it.

## 1.3.0 — 2026-09-11
The profile consolidation trigger is now daily instead of count-based: the pass runs
at the start of the first session of any day on which `identity/profile.md`'s
evidence log holds entries newer than its `last-consolidated` frontmatter date
(~10 entries was too slow in practice). The session-start hook now reports it in its
status line — `profile: N unconsolidated evidence entries — run the consolidation
pass (see conventions/profile-evaluation.md)` — silent when there's nothing to
consolidate, no `identity/profile.md`, or a pass already ran today. The consolidation
pass stamps `last-consolidated: <today>` when it runs. See `docs/how-it-works.md`,
"Session start: the clone freshens itself", and `conventions/profile-evaluation.md`.

## 1.2.0 — 2026-09-11
New **Stop hook** `journal-guard`: a session can no longer quietly end a day that
had brain commits without a same-day `journal/<today>-*.md` entry. It blocks the
stop once with a reason telling Claude to write the entry through the write
protocol, never blocks twice in a row, and always exits 0 (a brain problem must
never break a session's stop). Opt out per-session with `BRAIN_JOURNAL_GUARD=off`.
See `docs/how-it-works.md`, "Journal guard".

## 1.1.1 — 2026-09-10
brain-secret parsed bws columns and could print value fragments in `list`; now JSON-only.

## 1.1.0 — 2026-09-10
Zero-friction operations: reduce how often Claude needs to come back to you for
things it can just do. `brain-secret` (wraps Bitwarden Secrets Manager's `bws` CLI —
`list` prints ids/keys only, `get` prints a value for `$(brain-secret get NAME)`,
Claude never echoes it) and `brain-keepalive-install` (weekly LaunchAgent / systemd
timer / Windows `schtasks` one-liner that pings `claude` so the OAuth login never
lapses). `/brain:setup` now installs the keepalive and confirms secrets access.
New starter convention `conventions/standing-decisions.md` — pre-decided operational
calls (merge/push/tag/deploy, scratch resources, brainstorm defaults, secrets,
devices) so Claude doesn't ask for what's already decided. See `docs/zero-friction.md`.

## 1.0.0 — 2026-09-04
First release. SessionStart auto-pull hook (status line + setup nudges), `brain-write.sh`
on PATH, skills: `/brain:setup`, `/brain:todos`, `/brain:idea`, `write`, `profile`.
Replaces `setup.sh` and `tools/brain-*.sh`; Windows supported through the polyglot launcher.
