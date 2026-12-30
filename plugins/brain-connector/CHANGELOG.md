# brain-connector plugin — changelog

## 1.0.0 — 2026-12-31
First version. The brain plugin cannot be installed on a claude.ai account: claude.ai refuses
a plugin with a top-level `bin/`, and the brain plugin keeps `brain-write.sh` and its other
commands there so that they are on PATH. This companion holds only what a session without a
clone can use:

- **Session start:** one line that sends the session to the brain through the brain-remote
  connector. Silent where a clone or the brain plugin is present, because Claude Code syncs
  account plugins onto computers too.
- **`load-brain` skill:** the same steps on demand, also for claude.ai chats, which load an
  account plugin's skills but not its hooks.

Seen in Claude Duet in December 2026 with a test build: an account plugin's hook runs both in a
new session and in a resumed one, though in a new session the line can arrive after the first
step. This version leaves resumed sessions alone, since they still hold what they loaded.
