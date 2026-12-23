---
name: claude-duet
description: "How Claude Duet uses the brain: read the project note first, write after each step, one journal entry a day, propose only when nobody is there"
type: feedback
---

# Claude Duet and the brain

Claude Duet works as a main chat, channels, task threads and scheduled runs. Each is a
separate, short-lived session. None of them runs the brain plugin, so nothing pulls the
brain, prints its status line or checks for a journal entry: each session has to follow
this note. They reach the brain through the `brain-remote` connector (`docs/voice.md`);
load a tool's schema before its first call.

**Why:** Duet keeps its own memory, and a project that lives half there and half in the
brain is two records that drift apart. The brain stays the one record of projects; Duet's
memory holds pointers to it.

## Reading

- The brain is the source of truth for projects. Before project work, and before asking
  {{YOUR_NAME}} something a note may answer, read the project's own note.
- When the note's path is already known (from Duet's memory or a task brief), go straight
  to it with `brain_read`. Use `brain_index` only when it isn't: the catalog is large.
- On a voice call, read at most the one note that's needed.

## Writing

- Write after each meaningful step or decision, in the same turn where possible, to the
  matching note. Project decisions and state go to the brain first; Duet's own memory
  keeps a pointer and its operating notes.
- Use `brain_append` and `brain_edit` on shared notes. Never fully rewrite `TODO.md` or a
  project's main note: another session may have changed it since it was read.
- Every day with brain writes gets a dated journal entry. Nothing enforces this in Duet,
  so check before the day's work ends.
- No secrets. Never delete content to make a note smaller; move whole sections to a
  linked note instead (`docs/voice.md`, Known limits).

## Handing work on

- A task's brief names the note to read and the note to append to, and passes on these
  rules. A task thread starts without them otherwise.

## Runs with nobody in the conversation

- Morning briefs, check-ins and routines may read the brain. They propose changes and
  leave the writing to a session {{YOUR_NAME}} is in, unless {{YOUR_NAME}} has decided
  otherwise and that decision is written in this note.
