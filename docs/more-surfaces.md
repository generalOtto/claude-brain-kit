# More surfaces: second machine, Claude Code web, cloud sessions

## Another computer

**The one-sentence way** (recommended once the [GitHub MCP
connector](claude-ai-and-mobile.md) is set up — connectors are account-level, so
they're already on the new machine; verified mid-2026, and if the connector tools
don't appear in Claude Code there, the manual way below always works): open Claude
Code there and say

> *Bootstrap my brain: read `docs/bootstrap.md` from my `<your-brain-repo>` repo via
> the GitHub connector and follow it.*

Claude self-onboards — either **satellite** tier (connector-only, no git on the
device; right for casual boxes) or **full** tier (clone + repo-scoped deploy key).
Details: [bootstrap.md](bootstrap.md).

**The manual way** — the brain is just a repo, so a full setup is a two-liner plus
one command (assuming the machine already has GitHub auth):

```bash
git clone git@github.com:<you>/<your-brain-repo>.git ~/claude-brain
claude plugin marketplace add generalOtto/claude-brain-kit && claude plugin install brain@claude-brain-kit
```

Then run `/brain:setup` in a Claude Code session. It's idempotent and personalization
is already done, so it just wires `~/.claude/CLAUDE.md` and the retention setting;
the plugin's hook handles the session-start auto-sync.
Every Claude Code session on that machine now loads the brain *and* freshens the
clone on its own — writes push themselves the moment they're made, and sessions open
knowing whether the clone is fresh (the worktree flow + hook — see
[how-it-works.md](how-it-works.md)).

## Claude Code web (claude.ai/code)

Add your brain repo to the session — alone or alongside the repos you're working on.
The brain's repo-root `CLAUDE.md` auto-loads, so recall works immediately.

Treat web sessions as **read-mostly**: cloud sessions typically land their commits on
`claude/…` branches rather than `main`, so if a web session writes memories, merge
that branch afterwards (or ask the session to open a PR). For heavy writing days,
prefer desktop.

## Cloud/sandbox sessions (no git credentials)

Some cloud environments can't clone a private repo at all. If the GitHub MCP
connector is available there, use the same pattern as [claude.ai and
mobile](claude-ai-and-mobile.md): read `INDEX.md` first via the connector, open
matching notes, write memories as real commits.

## Claude Duet

Claude Duet works as a main chat, channels, task threads and scheduled runs. As observed
in December 2026 (Duet may change), each of its sessions is separate and short-lived, and
the brain plugin on your computers never reaches one. It reaches the
brain through the [`brain-remote` connector](voice.md). Set that up first, per that page;
in our use Duet then had the connector from the claude.ai account's connectors.

Three things make it work:

1. Put the `brain-connector` plugin on your claude.ai account: on claude.ai, **Customize >
   Plugins > Add**, then either the marketplace `generalOtto/claude-brain-kit` or an upload
   of the zipped `plugins/brain-connector` folder. It tells each new session to load the
   brain. The `brain` plugin itself cannot go there: claude.ai refuses a plugin with a
   top-level `bin/`. Claude Code syncs account plugins onto your computers too; there its
   hook stays silent when it finds the brain plugin or a clone (the `load-brain` skill is
   still listed). On Windows the hook needs Git for Windows, like the brain plugin's.
2. Tell Duet once, wherever it keeps standing instructions or memory, to follow
   `conventions/claude-duet.md` in the brain, and where your project notes are.
3. Keep `conventions/claude-duet.md` current. It is where a new Duet session learns how to
   read and write the brain.

The rules in short: read the project's note before project work, write after each step
(`brain_append` or `brain_edit` on a note that exists, `brain_write` for a new one), one
dated journal entry on any day with writes, and runs with nobody in the conversation
only propose.

In a new Duet session the plugin's line can arrive after the first step, which is
why step 2 still matters. No hook checks for a journal entry there.

## Obsidian as a viewer (optional)

The brain doubles as a perfectly ordinary [Obsidian](https://obsidian.md) vault — the
notes use frontmatter and `[[wikilinks]]`, so opening the clone as a vault gives you
graph view, backlinks, and comfortable human reading for free. If you want to
hand-edit through it:

- **Open the clone as the vault** (e.g. `~/claude-brain`) — no copy, no export.
- **Use the community Obsidian Git plugin** (unrelated to the Claude Code plugin) for
  your hand-edits (commit-and-sync with rebase pull). That's the *human* edit path;
  Claude's writes keep going through the worktree flow, and the two coexist because
  both end in pushes to `main`.
- The kit's `.gitignore` already excludes the parts of `.obsidian/` that shouldn't
  sync (workspace state, plugin runtime data — plugin data files can hold tokens).
  Committing your `.obsidian` app settings and theme is fine if you want the same
  viewer everywhere.

Strictly optional — the brain never depends on it, and Claude never writes through it.

## One brain, many surfaces — the mental model

Every surface is just a different transport to the same repo:

| Surface | Transport | Read | Write |
|---|---|---|---|
| Claude Code (desktop) | local clone + brain plugin | full | full (worktree → push to main) |
| Claude Code (satellite device) | GitHub MCP connector + [bootloader stub](bootstrap.md) | full | full (commits via connector) |
| claude.ai web + mobile | GitHub MCP connector | full | full (commits via connector) |
| Claude Code web | repo added to session | full | via `claude/` branches |
| Claude Duet | `brain-remote` connector + `brain-connector` plugin + `conventions/claude-duet.md` | full | appends, edits and new notes via connector |
| Claude Code, no clone, no claude.ai connector (API-key/Bedrock/Vertex auth) | `brain-remote` plugin → your remote server ([rule table](bootstrap.md#which-registration-reaches-the-brain--the-rule)) | full | full (guarded atomic commits) |
| Any browser, worst case | github.com itself | full | GitHub's editor |

Nothing here is a server you run — one plugin, one repo. If any surface breaks, the
others — and the repo — are unaffected.
