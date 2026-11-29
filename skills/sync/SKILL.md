---
name: sync
description: Bring the agent's three repos (trellis, trellis-knowledge, trellis-cron) in line with their remotes and report anything uncommitted, unpushed, or diverged. Use at the start of work on a different machine, after editing config elsewhere, or when the user says "sync".
argument-hint: "[--check]"
allowed-tools: Bash, Read
---

# /sync

For each of `~/projects/trellis`, `~/projects/trellis-knowledge`, `~/projects/trellis-cron`, inspect status first. Also run `git -C <repo> ls-files --unmerged` and resolve each operation marker with `git -C <repo> rev-parse --path-format=absolute --git-path <marker>`: `rebase-merge`, `rebase-apply`, `MERGE_HEAD`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`, `sequencer`. Inspect whether each resolved path exists; short status alone cannot detect a paused operation. If any marker exists or unmerged entries are present, report that repository as blocked and leave the operation to its owner. If inspection fails, report it as unverified and stop work on that repository. Never abort a peer's operation. Otherwise:

```bash
git -C <repo> fetch -q --prune
git -C <repo> status -sb
if git -C <repo> rev-parse --abbrev-ref @{u} >/dev/null 2>&1; then
  git -C <repo> rev-list --left-right --count @{u}...HEAD   # behind  ahead
else
  echo "no upstream (local-only branch)"
fi
```
A missing clone: with `--check`, report it without creating anything. Otherwise `gh repo clone <your-github-user>/<name> ~/projects/<name>`, except trellis-knowledge, which may be encrypted on GitHub: follow "New machine / new clone" in its `memory/reference_kb_encryption.md` (or its README) if so.

A failed fetch makes that repository's remote state unverified: report the failure and stop work on that repository; do not treat cached ahead/behind counts as current. Continue inspecting the others.

With `--check`, fetch may refresh remote-tracking metadata, but do not change working files, staging or HEAD, create missing clones, or push. Report only. Otherwise act per repo:

**trellis-knowledge** (direct-to-main)
Check these cases in order; repeat the status, unmerged-entry and operation-marker checks immediately before any operation that changes the working tree. Dirty means staged, unstaged or untracked files, including another session's work.

| State | Action |
|---|---|
| Dirty and behind, including diverged | Defer synchronization. Preserve file bytes, staged content and HEAD; report the dirty paths and ahead/behind counts. Never stash, autostash, reset or clean them. |
| Clean and only behind | `git pull --ff-only --no-autostash`. Stop on failure; do not substitute a rebase. |
| Clean and diverged | Use the repo's push script if it has one (it should reconcile the clean checkout before pushing). On any non-zero exit, stop and show its message; never substitute your own rebase. If it has none, report the divergence. |
| Ahead with no upstream commits missing | Push via the repo's push script if it has one (e.g. for an encrypted remote), never `git push` directly in that case. Publish committed work only, and defer if new upstream commits arrive while the checkout is dirty. |
| Dirty and up to date | Report dirty paths; preserve files and staging, no update needed. |
| Clean and up to date | Report it; no update needed. |

On any push-script non-zero exit, stop work on that repository and show its message; never claim it synchronized. Uncommitted work is never committed by `/sync`; point to `/update-state` for the owning session to save it. A successful Git exit is insufficient: also inspect status for unresolved entries after reconciliation and report any failure; never claim synchronization complete when it was deferred.

**trellis, trellis-cron** (PR flow)
- On `main`, clean, behind → `git pull --ff-only`.
- On `main` with local commits or edits → don't push. Report it: config changes go through a branch and a PR.
- On a feature branch → report branch, ahead/behind, and whether a PR exists (`gh pr list --head <branch>`). Push the branch only if it already has an upstream.
- A pulled change to `AGENTS.md`, `.claude/`, `.mcp.json`, or `hooks/` needs the affected session to relaunch. Say so.

Also check: `.env` exists in `trellis` and has every key named in `.env.example` (report names of missing keys, never values).

## Report

One table: repo · branch · ahead/behind · dirty? · action taken. Then anything that needs the user.

## Refresh before another skill

This section is a shared prerequisite, not a call to the full `/sync` workflow above.
It updates only the knowledge checkout and never pushes. A caller's dry-run or `--out`
mode skips refresh and identifies its inputs as the local snapshot, freshness unverified.
If other sessions work in the same repos, follow your shared-work coordination rules. A scheduled job does not claim or message for
coordination: if the ground is claimed, stop through the caller's incomplete-run path.

Run these exact local checks separately and retain the status result:

```bash
git -C ~/projects/trellis-knowledge status --porcelain=v1 --untracked-files=all
git -C ~/projects/trellis-knowledge ls-files --unmerged
git -C ~/projects/trellis-knowledge rev-parse --path-format=absolute --git-path rebase-merge --git-path rebase-apply --git-path MERGE_HEAD --git-path CHERRY_PICK_HEAD --git-path REVERT_HEAD --git-path sequencer
git -C ~/projects/trellis-knowledge rev-parse --abbrev-ref HEAD
git -C ~/projects/trellis-knowledge rev-parse --abbrev-ref --symbolic-full-name @{upstream}
```

Any unmerged entry stops refresh. Inspect each resolved operation path as a file or
directory. A successful read or an explicit is-a-directory error means present: stop and
leave the operation to its owner. An explicit not-found result means absent. Any other
error, or inability to distinguish those cases, means ambiguous: stop. Never abort
another session's operation. Short status alone is insufficient. Require branch `main`
and upstream `origin/main`; missing or different values stop the prerequisite instead of
assuming a fresh remote. A staged, unstaged or untracked path means dirty, but does not
by itself require a stop.

After the local checks pass, refresh only remote metadata and count commits:

```bash
git -C ~/projects/trellis-knowledge fetch -q origin
git -C ~/projects/trellis-knowledge rev-list --left-right --count HEAD...@{upstream}
```

The counts are **ahead, behind**, in that order. A failed fetch or count stops the
prerequisite with freshness unverified; cached counts do not prove freshness. Inspect
status and operation paths again after fetch, then apply these cases:

| State after successful fetch | Result |
|---|---|
| Behind is zero, clean or dirty | No checkout update needed. Preserve files, staging, HEAD and stashes; caller may continue using this snapshot, subject to the per-file write guard below. If ahead is nonzero, also report committed work not yet published. |
| Dirty and behind is nonzero | Defer; preserve all peer work, staging, HEAD and stashes. |
| Clean and both counts are nonzero | Stop: divergent history needs the owner's coordinated reconciliation, not a rebase here. |
| Clean, ahead is zero and behind is nonzero | Repeat all local checks and counts immediately before the update; only if this case still holds, run the command below. |

```bash
git -C ~/projects/trellis-knowledge pull --ff-only --no-autostash
```

On nonzero exit, stop: no retry, rebase, abort, stash or fallback. On success, repeat
the local checks and counts. Any unexpected dirty/operation state or remaining behind
commits means incomplete: report it, never clean it up. Successful verification lets
the caller continue from the refreshed checkout. Checks are point-in-time observations,
not a lock against arbitrary concurrent editors; coordinate with live writers.

Successful refresh outcomes are: clean/current, dirty/current, ahead with nothing behind,
and a verified fast-forward. All let the caller continue its reads and independent work.

**Before the caller's first edit or deletion of each knowledge path**, repeat the exact
full `status --porcelain=v1 --untracked-files=all` command above and inspect that path's
entry (including both paths of a rename). It must have no staged, unstaged or untracked
entry. A dirty target belongs to another writer: skip that write, deletion and staging,
preserve it byte-for-byte, and report the required update incomplete. Scheduled callers
with a RESULT contract use a final `RESULT: DEFERRED dirty knowledge target` only if no
required action failed; otherwise their FAILED result wins. Interactive callers report
the skipped update in prose. A dirty unrelated path does not block clean targets. This
applies to generated files and error-path writes too. Record the clean baseline and the
content this run writes. Immediately before staging/committing, verify every selected
path still contains only this run's changes: compare current bytes with the content this
run wrote, and use the full status read to detect unexpected staging or changed/deleted
paths. If ownership is uncertain or another edit appeared, leave it uncommitted and report it.
Prefer individual file paths, including this run's deletions. A caller's existing directory
pathspec is allowed only when every changed entry under it is verified as this run's own
using the same full status read and content checks. Otherwise list only owned files if
the caller's existing grants permit that, or defer the commit; never widen a grant here.
These are ownership checks, not exclusive filesystem locks.

A deferred, failed or unverified refresh stops dependent actions and knowledge writes.
Do not write an alert into the blocked checkout or commit somebody else's work. The
caller may perform only independent actions it explicitly preserves on this path; those
do not make refresh complete. Otherwise report the task incomplete, without escalating an
ordinary deferral as an emergency. A scheduled caller uses its failure result so the
existing runner reports to its owner.
