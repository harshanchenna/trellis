#!/bin/bash
# statusLine script: writes the account's 7-day usage snapshot for the usage governor
# and prints a short status line.
#
# Reads the statusline JSON Claude Code sends on stdin (documented in the CLI's own help text;
# checked against Claude Code 2.1.300). As of that version the input
# carries, when present, `rate_limits.seven_day` with `used_percentage` (0-100) and `resets_at`
# (unix epoch seconds). `rate_limits` is OPTIONAL: it's only sent for subscribers (or behind a
# spend-limit gateway) after the first API response of a session, and `seven_day` only while the
# API is actually reporting that window. On a fresh session, or a non-subscription auth, this
# input will have no rate_limits at all — see the fallback below.
#
# The weekly limit is account-wide, so whichever session wrote the newest snapshot has the
# account's current number; every session overwrites the same file, atomically (temp file, then
# mv), so a half-written read never happens.
#
# If .claude/settings.json already names a statusLine command, this script chains to it instead
# of replacing it: it runs first, writes the snapshot, then execs the previous command with the
# same stdin so its own line still prints.
set -uo pipefail

STATE_DIR="$HOME/.local/state/trellis"
USAGE_FILE="$STATE_DIR/usage.json"

INPUT=$(cat)

# Previous statusLine command to chain to, if any (set by .claude/settings.json wiring via
# TRELLIS_PREV_STATUSLINE so this script never has to parse settings.json itself).
PREV_CMD="${TRELLIS_PREV_STATUSLINE:-}"

WRITE_NOTE=""
RATE_LIMITS=$(echo "$INPUT" | jq -c '.rate_limits // empty' 2>/dev/null)
SEVEN_DAY_WINDOW=$(echo "$INPUT" | jq -c '.rate_limits.seven_day // empty' 2>/dev/null)
if [ -n "$RATE_LIMITS" ] && [ -z "$SEVEN_DAY_WINDOW" ]; then
  # No seven_day window this call: the governor could not use it, so keep the last snapshot
  # (another session may have written a good one) instead of replacing it.
  WRITE_NOTE="seven_day absent this call"
elif [ -n "$RATE_LIMITS" ]; then
  mkdir -p "$STATE_DIR"
  TMP="$(mktemp "$STATE_DIR/.usage.json.XXXXXX")"
  NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if echo "$INPUT" | jq --arg written_at "$NOW" \
      '{rate_limits: .rate_limits, written_at_utc: $written_at}' >"$TMP" 2>/dev/null; then
    mv "$TMP" "$USAGE_FILE"
  else
    rm -f "$TMP"
  fi
else
  WRITE_NOTE="rate_limits absent this call"
fi

SEVEN_DAY=$(echo "$INPUT" | jq -r '
  if (.rate_limits.seven_day.used_percentage | type) == "number" then
    "7d " + (.rate_limits.seven_day.used_percentage | tostring) + "%"
  else
    ""
  end' 2>/dev/null)

if [ -n "$SEVEN_DAY" ]; then
  LINE="$SEVEN_DAY"
elif [ -n "$WRITE_NOTE" ]; then
  LINE="7d: n/a ($WRITE_NOTE)"
else
  LINE="7d: n/a"
fi

if [ -n "$PREV_CMD" ]; then
  PREV_OUT=$(printf '%s' "$INPUT" | bash -c "$PREV_CMD" 2>/dev/null)
  if [ -n "$PREV_OUT" ]; then
    echo "$PREV_OUT | $LINE"
  else
    echo "$LINE"
  fi
else
  echo "$LINE"
fi
exit 0
