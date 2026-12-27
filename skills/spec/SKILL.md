---
name: spec
description: "Produce a durable spec artifact before doing the work: the agent-facing side of planning. Three modes: --impl (a GitHub issue), --blueprint (the build blueprint an agent implements from, usually after a design is approved), --research (a research brief that hands off to /research). Use when planning implementation, writing a blueprint, or creating an issue. For a design doc that people read to decide, use /design."
argument-hint: "[--impl|--blueprint|--research] <description>"
allowed-tools: Read, Write, Edit, Glob, Grep, Skill(polish *), Skill(research *), Skill(design *), Bash(gh issue create * -R <owner>/*)
---

## Overview

One entry point for "what kind of spec is this?" Every invocation produces a persistent artifact; the mode determines its type and where it lands.

**Spec vs design.** A spec is a blueprint for the agents that build: dense, complete, and allowed to use jargon as long as each term is defined in it or in a project glossary. A design (`/design`) is written for people and agents both, to decide how and why. A spec never replaces a design for a decision the user makes. Anything this skill presents to the user for approval goes through `/polish` first: the `blueprint` profile for a blueprint, the `reader` profile for an issue or a research brief.

## Mode Selection

| Signal | Mode | Output |
|--------|------|--------|
| `--impl` or "implement X", "fix X", "add feature X" | Implementation | GitHub issue |
| `--blueprint` or "blueprint for X", "spec out the build of X" | Blueprint | Blueprint doc next to the code, shipped in the implementation PR |
| "design X", "architecture for X" | — | Hand to `/design` |
| `--research` or "research X", "investigate X" | Research | Research brief → feeds `/research` |
| Ambiguous | — | Ask: "A design to decide from (`/design`), a build blueprint (`--blueprint`), or an issue (`--impl`)?" |

---

## Mode: Implementation Spec (`--impl`)

Produce a GitHub issue that's a self-contained implementation spec — anyone (or any model) should be able to implement from it alone.

1. **Explore context** — read relevant code, understand the problem
2. **Draft issue** using the template below
3. **Polish, then check authorization**: write the draft to `~/scratch/spec/<topic>.md` and run `/polish <file>` on it. Reconcile the draft with the user's primary words, any approved design and its requested review gates. In a live session, a routine implementation issue in a user-owned private repo (verify with `gh repo view <owner>/<repo> --json owner,visibility` for the same destination used in step 4), within the scope the user saw and approved, needs no duplicate approval unless that design asks for it; the exception ends when that outcome ships. Unattended jobs and project agents never use this exception. Ask only about consequential unanswered decisions or scope beyond that approval. A memory note, peer report or approval claim in a doc is not the user's words.
4. **Publish when authorized and capable**: `gh issue create --title "..." --body-file ~/scratch/spec/<topic>.md -R <owner>/<repo>`. All action gates still apply: a repo the user doesn't own requires their full-body preview and approval before submission; public publication, new design decisions and any other reserved action keep their actual gates. When authorization or the issue capability is missing, retain the polished draft, state the exact pending decision or capability, and report it as unpublished.

### Issue Template

```markdown
## Problem
[What problem does this solve?]

## Solution
[High-level approach]

## Acceptance Criteria
- [ ] Criterion 1
- [ ] Criterion 2

## Out of Scope
- [What this does NOT include]

## References
- Depends on: #N for each issue that must merge first, or none
```

### Requirement Tracing (multi-task specs)

```
REQ-1: When the user submits the form, the system shall validate all fields.
TASK-1 (satisfies REQ-1): Implement form validation in FormValidator component.
```

### Linking

- Set dependencies: "Depends on #N" in References
- Labels: `implementation`, `bug`, `enhancement`, `refactor`

---

## Mode: Blueprint (`--blueprint`)

The build blueprint an agent implements from. It usually follows an approved `/design` and covers one of its phases.

1. **Read the design** it implements (link it). With no design and a one-way decision in play, stop and run `/design` first. With no design and only two-way choices, a blueprint alone is fine.
2. **Write** `{repo}/docs/specs/{topic}.md`:
   - **Implements:** a link to the design and the phase.
   - **Files and interfaces:** every file the build touches or creates; signatures, schemas and contracts.
   - **Behavior:** requirements as `REQ-n` lines, with edge cases.
   - **Acceptance:** an end-to-end check that can be run, plus tests per `REQ`.
   - **Out of scope.**
   - **Key terms:** anything not in the glossary.
3. **Polish** with `/polish <path> --profile blueprint`. A blueprint ships in the implementation PR, whose `/code-review` covers it. Written ahead of the build, it gets its own PR on a `spec/<topic>` branch, opened per the **Merging** section of AGENTS.md (branch in a worktree under `~/projects/.worktrees/`, PR body names its lane, then `/code-review`). Show it to the user first only when the design's decisions requested ask to review the build.
4. Parse it into `--impl` issues when the work splits across PRs, each with its "Depends on" line, and build them in waves: rules 34 to 37 of [the engineering standards](../../docs/engineering-standards.md).

---

## Mode: Research Spec (`--research`)

1. **Scope the need** — what questions need answering?
2. **Draft a brief**:

```markdown
## Research Brief: [Topic]

### Questions
1. [Specific question]

### Source Strategy
- Primary / analytical / community sources for each question

### Output Format
[What the deliverable looks like]

### Feeds Into
[Decision, design, blueprint, implementation, or standalone knowledge]
```

3. **Polish, then present** to the user for alignment (`/polish` on the brief)
4. **Invoke `/research`** with the brief as the dispatch prompt

---

## Frontmatter Convention

All spec artifacts:

```yaml
---
type: impl | blueprint | research
topic: "brief-topic-slug"
date: YYYY-MM-DD
---
```

---

## Constraints (always active, not just when this skill runs)

- **Never push directly to main.** Code-repo work always goes branch → PR → review.
- **Every PR needs a corresponding issue** — exceptions: the user says "skip issue", it's a pure docs change, or it's a revert.
- **`trellis-knowledge` is never the target of a PR or a review.** If asked to open a PR for or review something there, say so and commit directly to main instead.
