#!/bin/bash
# PreToolUse hook: the kill switch.
#
# While ~/.local/state/trellis/HALT exists, refuses the next tool call of a self-initiated
# turn — a wake, a scheduled job, or a tap — so a long task stops at its next step instead of
# running to completion. It never refuses a turn the user started themself.
#
# Telling the two apart:
#   - A scheduled job (trellis-cron's bin/run-job) always sets TRELLIS_CRON_JOB in its
#     environment (see run-job's export). That's unambiguous: fail closed, always deny.
#   - An interactive session has no such marker. The signal here is the *origin* of the most
#     recent user-role turn in this session's own transcript (hook input's transcript_path),
#     the field that tells a human-typed message from a peer, subagent hand-back, task
#     notification, or scheduled prompt (origin.kind == "human" for a
#     message the user actually typed; anything else — a wake, a tap, a channel delivery — is
#     self-initiated from the hook's point of view).
#
# A turn with any tool calls writes its own tool_result back as a role=="user" record with no
# origin field (that's just how the transcript represents a tool's return value, not a new
# user turn). A skill invocation also writes its expansion body ("Base directory for this
# skill: ...", a re-invocation notice) as a role=="user" record with isMeta true and no origin,
# and a compaction summary is a role=="user" record with isCompactSummary true and no origin.
# None of those start a turn; the scan below skips all of them so it reaches the record that
# actually did.
#
# LIMITATION (known, not solved here): origin.kind is best-effort. A transcript
# that's missing, unreadable, or carries no origin field at all (older transcript format, or no
# user turn yet this session) can't be told apart from the user's own turn. By design,
# this hook fails *closed* for scheduled jobs (always deny under HALT, regardless
# of transcript state) and fails *open* for interactive sessions (allow when origin can't be
# determined) rather than risk refusing the user's own work. That means a HALT during an
# interactive session whose transcript origin can't be read will not stop it — a real gap, left
# for a future, more precise origin signal if Claude Code adds one to hook input directly.
#
# Must be fast and must never block when HALT is absent: the first check below is the only work
# done on the (overwhelmingly common) no-HALT path.
set -uo pipefail

HALT_FILE="$HOME/.local/state/trellis/HALT"
[ -f "$HALT_FILE" ] || exit 0

INPUT=$(cat)

deny() {
  local why="$1"
  local reason full
  reason="$(grep '^reason:' "$HALT_FILE" 2>/dev/null | head -1 | sed 's/^reason: //')"
  full="HALT is active (${reason:-no reason recorded}). $why"
  # The deny MUST reach Claude Code one way or another: if jq itself is missing or errors,
  # fall back to a plain-text stderr reason and a non-zero exit, which Claude Code also treats
  # as a blocked tool call. Silently falling through to exit 0 here would mean a broken jq
  # quietly allows every self-initiated call through while HALT is set.
  if OUT=$(jq -n --arg r "$full" \
      '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny", "permissionDecisionReason": $r}}' 2>/dev/null) \
      && [ -n "$OUT" ]; then
    echo "$OUT"
    exit 0
  fi
  echo "$full" >&2
  exit 2
}

# Scheduled jobs are always self-initiated: fail closed, no further checks needed.
if [ -n "${TRELLIS_CRON_JOB:-}" ]; then
  deny "This is a scheduled job (TRELLIS_CRON_JOB=$TRELLIS_CRON_JOB), which is always self-initiated."
fi

TRANSCRIPT=$(echo "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null)
ORIGIN_KIND=""
if [ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ]; then
  # Bounded tail for speed: the latest user turn is almost always near the end, and this hook
  # must stay fast. Walk backwards and stop at the first user-role message.
  ORIGIN_KIND=$(tail -n 300 "$TRANSCRIPT" 2>/dev/null | tac | python3 -c '
import json, sys
for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    try:
        d = json.loads(line)
    except Exception:
        continue
    if not isinstance(d, dict):
        continue
    msg = d.get("message") or {}
    if not isinstance(msg, dict) or msg.get("role") != "user":
        continue
    if d.get("isMeta") or d.get("isCompactSummary"):
        # Skill-expansion bodies ("Base directory for this skill: ...", re-invocations) and
        # compaction summaries are also role=="user" records with no origin field. They do
        # not start a turn either: skip past them the same as a tool_result record.
        continue
    content = msg.get("content", "")
    if isinstance(content, list):
        # Every tool call in a turn writes its result back as a role=="user" record too,
        # with no origin field. Those do not start a turn: skip past them to the record
        # that actually does (plain string content, or a list with something other than
        # just tool_result blocks).
        block_types = {c.get("type") for c in content if isinstance(c, dict)}
        if block_types and block_types <= {"tool_result"}:
            continue
    origin = d.get("origin") if isinstance(d.get("origin"), dict) else {}
    print(origin.get("kind", ""))
    break
' 2>/dev/null)
fi

if [ "$ORIGIN_KIND" = "human" ]; then
  exit 0  # the user started this turn; HALT never stops the user.
fi

if [ -n "$ORIGIN_KIND" ]; then
  deny "This turn's origin is '$ORIGIN_KIND' (self-initiated), not a turn the user typed."
fi

# Origin undeterminable (no transcript, parse failure, no user turn yet this session): fail
# open for interactive sessions, per the documented limitation above.
exit 0
