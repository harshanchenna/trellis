# Trellis

Trellis is a template for a single-user, persistent Claude Code agent: one that keeps a stable identity across sessions, accumulates knowledge instead of losing it at every context reset, and can run scheduled work unattended. It is not a framework or a multi-tenant product. It's a starting point for building an agent that works for one person, on their own stuff.

MIT licensed. See `LICENSE`.

## Architecture

Trellis splits into three repos, each with its own git flow:

| Repo (clone to `~/projects/`) | Holds | Git flow |
|---|---|---|
| `trellis` (this repo) | identity (`AGENTS.md`), `skills/`, `agents/`, `hooks/`, `.mcp.json`, `.claude/` adapter | branch → PR → lane |
| `trellis-knowledge` | everything the agent knows | commit straight to main, no PRs |
| `trellis-cron` | scheduled jobs: job files, runner, a `ping` helper, systemd timers | branch → PR → lane |

**Identity.** `AGENTS.md` is the agent's source of truth: who it serves, its invariants, how it behaves. `CLAUDE.md` just imports it (`@AGENTS.md`), so the same file works if you later add another harness. `skills/` holds procedures with no personal context baked in — they all say "the user," never a name. `agents/` holds subagent definitions (a `researcher` agent ships as an example). `hooks/` wires a `SessionStart` hook (fast-forwards the knowledge repo and a clean agent checkout so the session starts on current state) and a `PreToolUse` hook (`halt-guard.sh`, the kill switch for self-initiated work; see below).

**Knowledge tiers.** The knowledge repo is split by how often it's touched, not by topic:
- **Hot** — `memory/MEMORY.md`, an index, auto-loaded every session, capped small on purpose.
- **Warm** — `memory/*.md` (native memory files: user, feedback, project, reference) and `projects/<p>.md`, one doc per project/domain with its current state. Read the matching project doc before working in that domain.
- **Cold** — `docs/<p>/`, deep material found through a manifest file, not loaded in bulk.
- **Living logs** — an alerts file and rotating weekly rollups that hold only current state; resolved items get deleted and git history is the record.

**State ritual.** At the end of meaningful work, the agent runs `/update-state`: it updates the relevant project doc, files any cold docs, and commits + pushes the knowledge repo. Nothing persists unless it goes through this step — the next session starts from a fresh pull of the knowledge repo and nothing else.

**Scheduled jobs.** `trellis-cron` owns cadence: a job file says which skill runs, with what prompt, on what schedule, and where output goes. Unattended jobs act only within their latitude (reversible, non-outward-facing actions their skill allows) and otherwise record the result silently. A `ping` helper reaches the user, but only when something is blocked on them (a decision, credential, or approval only they can give) or critical (data loss, a service down, a deadline within days). A normal day produces no ping.

**Review lanes.** Changes to `trellis` and `trellis-cron` go through a PR even though the agent can merge some of them itself:
- **Fast** — config tuning, hotfixes outside `skills/`/`agents/`/`hooks/`, dead-config removal, docs: the agent merges once pushed.
- **Reviewed** — changes to `skills/`, `agents/`, `hooks/`, or the agent's own rules: `/code-review` first, then the agent merges.
- **User merges** — architecture changes, changes to the review gate itself, loosening an invariant, or anything that widens the agent's access (new MCP server, new permission, a hook that does more): the user's call, not the agent's.

Every repo the agent doesn't own gets a human merge; invariant 1 holds everywhere — nothing goes to an external repo until the user has previewed the full body.

**Brakes on self-initiated work.** Anything the agent starts without being asked (a wake, a scheduled job, a follow-up) checks two things first. The halt file, `~/.local/state/trellis/HALT` (`scripts/halt "reason"`, `--off`, `--status`): while it exists, the `halt-guard.sh` hook denies the next tool call of any self-initiated turn, never one the user typed. The usage governor (`scripts/usage-governor`) reads a weekly-usage snapshot, written by `scripts/statusline.sh` in a terminal session or by `scripts/usage-snapshot` from sessions with no terminal, and throttles by row: only blocked-on-the-user or critical work when usage is high with days left, one bite-sized item when ahead of an even weekly pace, normal otherwise. The user's own requests are never throttled. `scripts/test-halt-governor.sh` exercises all of it against fake state. For long-running sessions that pace themselves, `scripts/partner-wait <project>` is a background heartbeat that exits, and so wakes the session, on a new inbox line (an `info` row marked `"wake": false` waits for the next wake), a change to a board line naming it, after about 50 minutes of quiet, or at a clock time set with `scripts/partner-wait --due <project> <time>`.

## Repo layout (this repo)

    AGENTS.md       source of truth (CLAUDE.md just imports it)
    skills/         procedures, no job context
    agents/         subagent definitions
    hooks/          session-start (pull knowledge, update a clean checkout), halt-guard (stop self-initiated work under HALT)
    scripts/        halt, usage-governor, usage-snapshot, statusline.sh, partner-wait, reddit.py, test-halt-governor.sh
    .mcp.json       MCP servers you've wired up; a private server should read its own key from .env
    .claude/        Claude Code adapter: settings.json + symlinks to skills/ and agents/
    templates/      starter skeletons for trellis-knowledge and trellis-cron

## Quick start

    git clone <your-fork-url> ~/projects/trellis
    cd ~/projects/trellis
    claude

Then inside the session, run `/setup`. It interviews you on what the agent is for, checks prerequisites, creates or clones the knowledge repo (seeded from `templates/knowledge/`), wires up memory and `.env`, optionally sets up the scheduled-jobs repo (seeded from `templates/cron/`), and verifies each step.

The agent exists only when launched from this repo. Nothing is installed into global `~/.claude` config. A different harness gets its own adapter directory next to `.claude/`; `AGENTS.md`, `skills/`, `agents/` stay as they are.

## Shipped skills

| Skill | What it does |
|---|---|
| `setup` | Guided first-run setup: interview, prerequisites, knowledge/cron repo bootstrap, verification. |
| `startup` | Orient at the start of a session or after compaction: sync knowledge, read project state, report what changed. |
| `sync` | Bring the three repos in line with their remotes and report anything uncommitted, unpushed, or diverged. |
| `update-state` | Persist what a session learned and did into the knowledge repo, then commit and push. |
| `init-project` | Create a new project/domain in the knowledge repo, or change an existing one's scope. |
| `spec` | Produce a durable spec artifact before doing the work: an implementation issue, a design doc, or a research brief. |
| `research` | Structured research: a quick inline lookup, a deep multi-agent dig, or a full staged sprint with persistent artifacts. |
| `code-review` | Review a pull request for bugs, logic errors, and repo-convention compliance. |
| `design-review` | Review a pull request for architectural fit, feasibility, and completeness. |
| `skill-builder` | Build a new skill from an idea or from completed work ("turn what we just did into a skill"), or rework an existing one, through design, tests and `/code-review`. |
| `cron-builder` | Turn an existing skill or script into a scheduled job: cadence, latitude, the job file, and a proven systemd run. |
| `self-improve` | Improve the agent or a named system while delivering what was already promised: start from the user's own words, search defects, process and paradigm, and carry the strongest change through review, merge and a check in real use. |
| `dream` | Nightly consolidation: reconcile the last day into memory and project docs, audit older memory, prune stale rollups. |
| `huddle` | Gather every running session's state, reconcile collisions, write one chores list, and hand each session its part back. `--settle` checks which asks waiting on the user are already done, moot or an agent's. |
| `design` | Write a design doc from an agreed outline, one per milestone, in a declared length class; polished and reviewed before the user decides, with at most 5 decisions for the user and the agents' own choices in a veto list. A design too big for one PR is built in dependency waves (`docs/engineering-standards.md`, rules 34 to 37). |
| `polish` | Get any doc ready for the user: length class, structure, key terms, the risk and ask up front, and a cold-reader check. |
| `dispatch` | Route a task to the session that owns its domain, and start that session if it isn't running. |
| `iterate` | The persistent loop for a project agent: a background heartbeat, whatever is due from its charter, a line when something happened. |
| `voice` | Draft and check text in the user's own voice, and learn from their corrections. |
| `publish-trellis` | Export a generalized, secret-scanned snapshot of your private agent into a public template repo like this one, gated by an allowlist and a denylist scan, for your own review before you ever push it. |

## Templates for the other two repos

`templates/knowledge/` and `templates/cron/` hold starter skeletons for `trellis-knowledge` and `trellis-cron`: empty directory structure, a starter `MEMORY.md`, example project docs, a manifest script, a job-file format, and the `ping` helper. `/setup` copies from these when it bootstraps the other two repos; you can also use them by hand if you want to see the shape before running setup.

## Changing config

Branch → PR → `/code-review`. `/self-improve` proposes changes the same way.

A re-review covers only the commits pushed after the last review, and each review comment records the head it covered and the procedure version it ran. Skill changes run the repository's own tests as well as plan and routing checks, and execution claims rest on fixed fixture outcomes; a plan-only pass is not an execution result (see `skills/skill-builder/`). Extraction from completed work separates reusable steps from task facts, extends an existing skill where one owns the outcome, and checks a fresh task with changed inputs (`skills/skill-builder/extraction.md`).

Skills that refresh the knowledge repo before acting share one bounded prerequisite in `skills/sync/SKILL.md`: it preserves dirty work, never autostashes a peer's edits, stops on a paused rebase or merge, and permits only a clean fast-forward. `/update-state` can save its own paths while a refresh is deferred, and a push that needs remote reconciliation waits until the shared checkout is clean.
