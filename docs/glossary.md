# Glossary

This is the shared vocabulary for the agent's docs. Each doc still defines the terms it relies on in its own key-terms section; the glossary is the fallback.

To add a term, write a one-line plain definition in the right section, and add where it's defined in full when that exists. `/design-review` reads this file. When a term changes meaning, edit its entry here rather than adding a near-duplicate.

## Sessions and coordination

| Term | Meaning |
|---|---|
| Owner / the user | The one person the agent serves. They set intent, hold one-way doors, and merge in their own lane. |
| Partner | A long-running agent session that owns one domain end to end. It paces itself from inside its own session, not with a scheduled task. |
| Project agent | A separate agent with its own repo and its own rules, managed by one partner. It is not the agent itself. |
| Board | `board.md` in the knowledge repo: the shared list of open cross-session items, each with an owner and what it waits on. |
| Claim | A line in `claims.md` (local, never committed) saying which session holds shared ground (a machine, the network, backups) until when. |
| Heartbeat | A partner's background wait (`scripts/partner-wait`) that wakes the session on new work or after about 50 minutes of quiet (inside the one-hour prompt cache). |
| Halt file | `~/.local/state/trellis/HALT`, created by `scripts/halt`. While it exists, self-started work stops at its next tool call. |
| Governor | `scripts/usage-governor`. It throttles self-started work by weekly usage, read from a snapshot that `scripts/statusline.sh` or `scripts/usage-snapshot` writes. With `--improvement`, improvement work gets a reserve row (one bite-sized item per wake, exit 3) on days ordinary work would simmer or be ahead of pace, until usage reaches 95%. |

## Decisions and gates

| Term | Meaning |
|---|---|
| One-way door / two-way door | A decision that is hard to undo versus one a later change can reverse. One-way doors always go to the owner. |
| Real gate | An action that waits for the owner whatever else is true: outward-facing or destructive actions, anything public, widened access. The list is in `AGENTS.md` under **Gating on the user**. |
| Lane | Who merges a PR on the agent's own repos. *Fast*: the agent merges once pushed. *Reviewed*: after a full `/code-review` with findings fixed, the agent merges. *The user merges*: the review gate, the merge rules, the brakes and access. Defined in `AGENTS.md` **Merging**. |

## Docs

| Term | Meaning |
|---|---|
| Design | A doc for people and agents to decide from: problem, background, key terms, the design, alternatives, phases, decisions requested. |
| Spec / blueprint | The agents' build plan for an approved design: files, interfaces, requirements, acceptance checks (`/spec`). |
| Length class | A doc's declared size, from half-pager up to six-pager (the maximum), at about 3 minutes a page. |
| Cold-reader check | A fresh agent with no context reads the doc and restates the problem, the ask and the main risk. The doc ships only when its restatement matches. |
| Knowledge tiers | *Hot*: the memory index that loads every session. *Warm*: memory files and per-project docs. *Cold*: long-form docs, found through the manifest. |
