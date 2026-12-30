---
name: load-brain
description: Load the user's brain (their private notes repo) through the brain-remote connector. Use when the user mentions their brain, or a project, device or decision it may cover, in a session that has the brain_index and brain_read tools but no local clone of the brain.
---

# Load the brain through the connector

Skip this when the session has a local clone (`~/claude-brain`, or a status line from the
brain plugin) or has already loaded the brain.

1. Load the schema of `brain_read` if it is deferred.
2. In Claude Duet, read `conventions/claude-duet.md` and follow it. Elsewhere, or if that
   note does not exist, call `brain_index` with `bootloader: true` and follow the bootloader.
3. Read the note for the project or subject at hand, by its path when it is known. Call
   `brain_index` only when it is not.

If the `brain_*` tools are not in the session, say so in one line and carry on without them.
