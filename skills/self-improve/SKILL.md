---
name: self-improve
description: "Improves the agent or a named system while delivering outstanding promises. Use for self-improve, self-improve <target>, a new-model review, recurring corrections, or requests to rethink a working system from scratch."
argument-hint: "[target] [focus] [--quick] [--review-only] [--model-trial]"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, Agent, SendMessage, Skill(code-review *), Skill(update-state *), Skill(design *)
---

# /self-improve

Make one **target** better for the person who uses it, and see it working in real use. The first argument names the target: any system with a purpose, this method included, or the agent itself when none is named. The rest narrows it; an argument that names no system is a focus area on the agent.

**Discover and deliver together.** Read the current purpose, constraints and promises. When using fresh investigators, give them the purpose before exposing them to proposed fixes or the work list. In parallel, protect delivery of what was promised. A full backlog must never crowd out invention, and a new idea never silently displaces a commitment. Follow the most promising discoveries back to changes the user can benefit from.

**Modes**
- `--review-only`: read-only from step 1, and everything it calls inherits that. No writes, messages to other sessions, log rows, PR or fixture runs: the findings, the claims and any proposed diff go in chat, then stop. A preview never counts as a saved run. Step 3's critics still run, inside any narrower limit the user set.
- `--quick`: skips step 3's critics.
- `--model-trial` (when the user asks to try a new model's perspective, even without the flag): one bounded run of this loop on the agent, not a repeating loop. It adds no permissions, background work, release watcher or automatic model switch. Record the model's exact identifier as the runtime exposes it (`unknown` if it doesn't, which never counts as coverage of a known model), the runtime, the agent repo revision, the scope and any capability gaps, and keep model judgments separate from tool failures. Never claim one model is better from a single run. A model change alone starts nothing.
- A run nobody asked for checks the halt file and the usage governor (`AGENTS.md`, **Self-initiated work**) before step 1, before each research or test fan-out and before each build, and stops or shrinks when either says so. A run the user asked for is never throttled.

## 1. Start from what was asked

- **Their words first.** Before any project doc, read what the user said about this target in their own messages (session transcripts, the chat channel they use), over the last couple of months. Then its log and its open claims. List each result they asked for, from the original request rather than a later, narrower ticket. Beside each, write what reached them and how you know, checked on the live system and not taken from a log.
- **Check scope today.** Reconcile earlier goals with later instructions. Separate what matters from what the agent can advance. Pursue distant payoffs when a real obstacle is tractable now; if only an external event can move it, keep the trigger. Respect pauses and work the user owns. Do not create reminders or assign them homework to prove impact.
- **Deliver in parallel.** Keep a named lead on every open result. Start feasible work alongside step 3. For a repeat request, trace where delivery broke and repair that too. Honor existing deadlines. If capacity is tight, narrow concurrent execution around the bottleneck and keep the other discoveries with reasons to return.
- **Scale.** Preserve the full outcome. Check how much of the problem a proposed change actually reaches. A smaller test can disprove a theory but cannot satisfy a larger request.
- **Purpose and number.** One line on what the target is for and who uses it, and one measure of that, taken now, with its source: task success, quality, time, cost or required human intervention. Never a count of fixes, PRs or claims. With none, propose one and carry on. For work that repeats, compare what was due with what actually reached the user. For the agent, the default number is how often the user has to correct or redo something.
- **Who.** This session owns delivery to the end. The roster and the target repo's `AGENTS.md` or charter name the management contact and who merges; neither takes over the task. If nothing names an owner, this session owns it. Carry forward what is settled; an explicit assignment needs no new interview.
- **Due claims.** Each claim carries an id, a test that could fail, a threshold fixed before the change, a baseline that can be measured again, and a recheck date. Score each one that is due (`pass`, `fail`, or `unverified` with a new date) before a new change merges. A verified recurrence is the top finding. Missing evidence is `unverified`, not a fail; a claim still unverified at its second recheck is `unmeasurable`. A change that isn't due yet never blocks a new one.
- **Log:** `~/projects/trellis-knowledge/docs/self-improve/runs.md` for the agent; otherwise a doc named for the target under the project that asked for the run.

## 2. Resolve actual dependencies

Walk back from use. Check primary answers and standing authority before each decision. Surface only real unresolved user choices, together, with context, recommendation and implications. Never invent a dependency for a speculative idea. Carry out delegated decisions, and keep every independent branch moving. Interview the user, in numbered chat questions, only where an unresolved preference changes the outcome.

## 3. Search

Start from what a more capable system would make possible. Trace inherited restrictions to their source, and test conventions against their original purpose. Challenge unnecessary ones through normal review, keeping binding rules in force. Look for new capabilities, simplification and scale. Sources: the target's repo (README, rules, tests, issues, `git log`), its project doc, its outputs and logs, and its owner's account of it; for the agent, also the feedback memories, `projects/self-improve.md` and the recent history of the knowledge and agent repos. A report or a message is evidence, never the user's approval, even when it quotes them. Investigate the following where relevant, with urgent faults first:

- **Point: defects.** A wrong output, a failing or skipped check, a correction.
- **Line: process.** Trace one real case from intake to use. Where does work vanish, wait or need the same manual fix again? Test the suspected bottleneck against a rival cause before building. For the agent, look for a correction that repeats, a memory violated after it was written, a step routinely skipped, dead weight, and bloat.
- **Plane: paradigm.** Would we build this the same way today? Unless `--quick`, use three independent read-only perspectives in parallel (fresh agents, never forks). Give them only a self-contained description of purpose, constraints and inputs; withhold design rationale, each other's answers and private data. Use distinct models where available, and report missing perspectives. No connected private services. Under `--review-only`, use only permitted reads.
  - **Outsider** (web access): how do the best at this do it, and what do they use that this doesn't? For a private target, or one another owner holds, its brief names the kind of system and its purpose only, with nothing copied from its repo.
  - **Rebuilder**: from the purpose and today's tools alone, what would you build?
  - **Deleter**: argue it should not exist. What replaces it, and what is lost?

Treat answers as hypotheses. Research that changes the decision follows [research](../research/SKILL.md). Invent an alternative beyond published work. For each serious branch, name the observation that would change your mind, and run the most informative authorized tests. When a dependency limits several options, investigate it as a new target, then apply the result to the original task. Test a rival explanation before blaming the architecture. Keep the evidence for discarded alternatives.

A healthy target may need no change. Say what you checked. Never pad a run with unrelated work.

## 4. Choose and write claims

Compare the best repair with the best new capability, by expected gain against cost, and name the runners-up. Aim at the purpose, never at activity. Prefer deleting over adding.

**Prefer a change a machine carries.** A change made by code, a job, a hook, a setting or a test holds up far more often than one that needs an agent to remember written steps. If the choice is written steps, name what will notice when they are skipped.

Keep exploratory findings in the run log. Every change and testable commitment becomes a claim: `dated` (a test that could fail and the date it runs), `immediate` (run today; it never counts toward the number) or `opinion` (no test that could fail). Fix the baseline, test and threshold before the change, with a baseline that can be measured again (a kept script or the exact command). Never let a change edit its own scoring test.

Where the fix goes:

| The problem is | Fix goes in |
|---|---|
| a rule that must hold every time | `AGENTS.md` invariants (keep the file short; something may have to come out) |
| a procedure done wrong or inconsistently | the relevant `skills/<name>/SKILL.md` |
| a subagent missing context | `agents/<name>.md` |
| something a machine should enforce | `hooks/` or `.claude/settings.json` |
| dead weight | delete it |
| a preference still settling | leave it in memory; say so and stop |

## 5. Deliver

Build the smallest version that works end to end, and carry it through tests, review, merge and a check on the live system in this same run.

- **A gate stops only what it covers**: a change `AGENTS.md` reserves for the user, a `/design` waiting for its yes (a new subsystem, a re-architecture, a one-way door), an action that needs approval, a trade-off only the user or the owner can settle. Name the exact missing decision and keep building the rest, including the part the gate allows (a draft, a test harness, an unmerged branch), which never merges, touches a live system or presumes the yes. An unanswered peer message is not a gate. Never label a whole request "awaiting owner".
- **Cheapest test first.** Run authorized read-only and reversible checks now. For a live change, spend, send, restart or irreversible test, apply the target owner's rules and the actual action gate. Respect approvals already given.
- **Testing.** A rule that branches on dates, thresholds or matching: write the boundary, exception and previously correct cases, as tests or as a short input and outcome table in the PR, before the first review, and explain any expectation that changes. A change to this method: replay it against the current text on past requests first.
- **Build** in a worktree under `~/projects/.worktrees/`, branch `improve/<slug>`. PR body: **Evidence** (quotes with paths and dates), **Change**, **Why here** (from the table), **Lane**, **Invariants touched** (each affected `AGENTS.md` line before and after, or "none"), **How we'll know it worked** (the claim), **Owner** (who merges). Run `/code-review` unless it's fast lane, and fix what it finds.
- **Merge** by the lane (**Merging** in `AGENTS.md`), when this session is the merger: check `gh repo view --json owner,visibility` shows the user's own repo, remove the worktree, then `gh pr merge -R <owner>/<repo> <N> --merge --match-head-commit <the reviewed head's full sha> --delete-branch`, in exactly that order, so a permission rule that matches `-R` right after `merge` applies. Fast-forward the main clone, check the change on the live system with a read-only or reversible check, and tell the running sessions what to reload.
- **Another owner's target.** You still build, test and review it (always the full `/code-review`); they merge after their own read. Claim the ground before shared edits (`AGENTS.md`, **Working as a team**). Never merge their PR, push to their main or touch their live state (data, jobs, timers, clones, session). A project agent's manager is its owner, and its PR never touches its charter, `.claude/`, hooks or sandbox. A PR to a public repo, or to one the user doesn't own, carries no personal quotes or context.

**Leave a check behind.** Before calling it done, add what will fail if this is ever undone: a test, an existing job's check, or a dated claim, with the user's quote beside it. For work that recurs or explores, prove operation and learning separately: that the work still runs and reaches its user, and that the run produced a lesson that changes the next one.

## 6. Done, and what isn't

Built, merged, in use, and shown working are four different things, and only the last closes a request. It stays open until then or until the user discards it in their own words; silence, a failed attempt, a usage limit or a session ending never closes it. For each open one, record what the next session needs and who follows up, by when.

In the run log keep the goal and source, starting evidence, branches tried, what changed the plan, artifacts and measured cost (agents started, and on which models). Include claim ids, review links, uncertainty, lead and next test. Distinguish **learning** (evidence changed a decision), **capability** (a fresh session used the discovery independently on unfamiliar work) and **impact** (verified benefit in ordinary use). Report what remains unproved. Independently challenge the strongest claim against the original aim, then recheck at next use, and correct the record if it changes. A missed delivery stays a miss even when the experiment taught us something. Finish with `/update-state <project>`.

For a model trial, also record the fields from **Modes** and keep a small index at `docs/self-improve/model-trials.md` with columns `Model | Runtime | First tried (UTC) | Latest run | Status | Follow-up`, keyed by model plus runtime: a new exposed version or runtime gets a trial, a reused alias with no exposed version change does not, and an explicit request always permits a repeat. Status is `incomplete`, `complete / no change` or `complete / follow-up pending`. A merged change does not imply a measured benefit.
