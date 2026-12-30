---
name: claude-duet
description: "How Claude Duet uses the brain: project note first, write after each step, a journal entry a day, never unattended"
type: feedback
---

# Claude Duet and the brain

Claude Duet works as a main chat, channels, task threads and scheduled runs. Each is a
separate, short-lived session. The `brain-connector` plugin, installed on the claude.ai
account, tells a new session to read this note (seen in December 2026; Duet may change).
Nothing there pulls the brain or checks for a journal entry: each session has to follow this
note. Sessions reach the brain through the `brain-remote` connector (set up per
`docs/voice.md`); load a tool's schema before its first call.

**Why:** Duet keeps its own memory, and a project that lives half there and half in the
brain is two records that drift apart. The brain stays the one record of projects; Duet's
memory holds pointers to it.

## Reading

- The brain is the source of truth for projects. Before project work, and before asking
  {{YOUR_NAME}} something a note may answer, read the project's own note.
- The connector's own instruction is to call `brain_index` first. One exception here, to
  save context once the catalog has grown: when the note's path is already known (from
  Duet's memory or a task brief), go straight to it with `brain_read`.
- On a voice call, read at most the one note that's needed.

## Writing

- Write after each meaningful step or decision, in the same turn where possible, to the
  matching note. Project decisions and state go to the brain first; Duet's own memory
  keeps a pointer and its operating notes.
- Use `brain_append` and `brain_edit` on notes that exist. Never fully rewrite `TODO.md`
  or a project's main note with `brain_write`: another session may have changed it since
  it was read.
- A new note, and the day's journal entry, is created with `brain_write` (the other two
  refuse a file that does not exist).
- Every day with brain writes gets a dated journal entry. Nothing enforces this in Duet:
  before the day's work ends, look for today's line in the journal catalog that
  `brain_index` returns, and write the entry if it is missing.
- No secrets. Never delete content to make a note smaller. A note near the connector's
  size limit is split by moving whole sections to a linked note (`docs/voice.md`, Known
  limits); if it is already over the limit, leave the split to a Claude Code session.

## Handing work on

- A task's brief names the note to read and the note to append to, and passes on these
  rules. A task thread starts without them otherwise.

## Runs with nobody in the conversation

- Morning briefs, check-ins and routines may read the brain. They never change it
  unattended: they propose, and a session {{YOUR_NAME}} is in does the writing. This is
  the same rule as the to-do digest (`conventions/todo-list.md`).
