#!/usr/bin/env bash
# scripts/test-halt-governor.sh — exercises scripts/halt, scripts/usage-governor,
# scripts/usage-snapshot, scripts/statusline.sh, and hooks/halt-guard.sh against fake state, in an isolated $HOME so it never touches the real
# ~/.local/state/trellis. Run: bash scripts/test-halt-governor.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_HOME="$(mktemp -d)"
export HOME="$TEST_HOME"
STATE_DIR="$HOME/.local/state/trellis"
USAGE_FILE="$STATE_DIR/usage.json"

PASS=0
FAIL=0

cleanup() { rm -rf "$TEST_HOME"; }
trap cleanup EXIT

check() {
  local desc="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok   - $desc"
  else
    FAIL=$((FAIL + 1))
    echo "FAIL - $desc (got '$got', want '$want')"
  fi
}

echo "== scripts/halt =="

OUT=$("$REPO_ROOT/scripts/halt" --status)
check "halt --status with nothing set reports not active" "$OUT" "halt: not active"

"$REPO_ROOT/scripts/halt" "test reason" >/dev/null
[ -f "$STATE_DIR/HALT" ]
check "halt creates HALT file" "$?" "0"
grep -q "^reason: test reason" "$STATE_DIR/HALT"
check "HALT file records the reason" "$?" "0"
grep -q "^set_at_utc:" "$STATE_DIR/HALT"
check "HALT file records a timestamp" "$?" "0"

OUT=$("$REPO_ROOT/scripts/halt" --status)
echo "$OUT" | grep -q "halt: ACTIVE"
check "halt --status reports ACTIVE while set" "$?" "0"

"$REPO_ROOT/scripts/halt" --off >/dev/null
[ ! -f "$STATE_DIR/HALT" ]
check "halt --off removes HALT file" "$?" "0"

echo
echo "== scripts/usage-governor =="

rm -f "$USAGE_FILE"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "no usage.json -> unknown (exit 5)" "$?" "5"

mkdir -p "$STATE_DIR"
NOW=$(date -u +%s)
WEEK=$((7 * 24 * 60 * 60))
WRITTEN_NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# Row 5 (normal): u well under e, far from reset.
RESETS_AT=$((NOW + WEEK / 2))
cat >"$USAGE_FILE" <<EOF
{"rate_limits": {"seven_day": {"used_percentage": 10, "resets_at": $RESETS_AT}}, "written_at_utc": "$WRITTEN_NOW"}
EOF
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "u=10 e~50, far from reset -> normal (exit 0)" "$?" "0"

# Row 3 (ahead-of-pace): u > e, u < 70.
RESETS_AT=$((NOW + WEEK - 3600))
cat >"$USAGE_FILE" <<EOF
{"rate_limits": {"seven_day": {"used_percentage": 50, "resets_at": $RESETS_AT}}, "written_at_utc": "$WRITTEN_NOW"}
EOF
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "u=50 e~0 -> ahead-of-pace (exit 3)" "$?" "3"

# Row 2 (simmer): u >= 70, more than 2 days to reset.
RESETS_AT=$((NOW + 4 * 24 * 60 * 60))
cat >"$USAGE_FILE" <<EOF
{"rate_limits": {"seven_day": {"used_percentage": 85, "resets_at": $RESETS_AT}}, "written_at_utc": "$WRITTEN_NOW"}
EOF
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "u=85, 4d to reset -> simmer (exit 2)" "$?" "2"

# Row 2 does NOT apply with <= 2 days to reset even at high u; falls through to ahead-of-pace or normal.
RESETS_AT=$((NOW + 1 * 24 * 60 * 60))
cat >"$USAGE_FILE" <<EOF
{"rate_limits": {"seven_day": {"used_percentage": 85, "resets_at": $RESETS_AT}}, "written_at_utc": "$WRITTEN_NOW"}
EOF
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
RC=$?
[ "$RC" = "2" ]
check "u=85, 1d to reset -> NOT simmer (exit != 2)" "$([ "$RC" != "2" ] && echo ok || echo bad)" "ok"

# Row 1 (HALT) wins over everything, even a normal-looking usage.json.
RESETS_AT=$((NOW + WEEK / 2))
cat >"$USAGE_FILE" <<EOF
{"rate_limits": {"seven_day": {"used_percentage": 10, "resets_at": $RESETS_AT}}, "written_at_utc": "$WRITTEN_NOW"}
EOF
"$REPO_ROOT/scripts/halt" "testing halt row" >/dev/null
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "HALT set -> row 1 regardless of usage (exit 1)" "$?" "1"
"$REPO_ROOT/scripts/halt" --off >/dev/null

# A snapshot nobody has refreshed is a floor: a throttle it shows still holds, nothing else does.
write_snapshot_aged() {
  # $1 = the written_at_utc value to store, verbatim ("" to omit the field)
  # $2 = used_percentage (default 85), $3 = resets_at (default 4 days ahead)
  local written="$1" used="${2:-85}" resets_at="${3:-$((NOW + 4 * 24 * 60 * 60))}"
  if [ -n "$written" ]; then
    echo "{\"rate_limits\": {\"seven_day\": {\"used_percentage\": $used, \"resets_at\": $resets_at}}, \"written_at_utc\": \"$written\"}" >"$USAGE_FILE"
  else
    echo "{\"rate_limits\": {\"seven_day\": {\"used_percentage\": $used, \"resets_at\": $resets_at}}}" >"$USAGE_FILE"
  fi
}
SEVEN_HOURS_AGO=$(date -u -d "@$((NOW - 7 * 60 * 60))" +%Y-%m-%dT%H:%M:%SZ)

write_snapshot_aged "$SEVEN_HOURS_AGO"
OUT=$("$REPO_ROOT/scripts/usage-governor" 2>&1)
check "7h-old snapshot at u=85, 4d to reset -> simmer still holds (exit 2)" "$?" "2"
echo "$OUT" | grep -q "stale: snapshot is 7h0[0-9]m old"
check "stale row is marked stale and says how old the snapshot is" "$?" "0"

write_snapshot_aged "$SEVEN_HOURS_AGO" 50 $((NOW + WEEK - 3600))
OUT=$("$REPO_ROOT/scripts/usage-governor" 2>&1)
check "7h-old snapshot at u=50, e~0 -> ahead-of-pace still holds (exit 3)" "$?" "3"
echo "$OUT" | grep -q "stale"
check "stale ahead-of-pace row is marked stale" "$?" "0"

write_snapshot_aged "$SEVEN_HOURS_AGO" 10 $((NOW + WEEK / 2))
OUT=$("$REPO_ROOT/scripts/usage-governor" 2>&1)
check "7h-old snapshot showing no throttle -> unknown (exit 5), never normal" "$?" "5"
echo "$OUT" | grep -q "shows no throttle"
check "stale unknown line says the old number shows no throttle" "$?" "0"

write_snapshot_aged "$SEVEN_HOURS_AGO" 85 $((NOW - 60))
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "7h-old snapshot whose week has ended -> unknown (exit 5)" "$?" "5"

write_snapshot_aged "$SEVEN_HOURS_AGO" 85 $((NOW + 30 * 24 * 60 * 60))
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "7h-old snapshot with an impossible reset (30d ahead) -> unknown (exit 5)" "$?" "5"

# A reset time the shell can't do integer math on must not crash the governor (a crash exits 1,
# which is the HALT row's code).
write_snapshot_aged "$WRITTEN_NOW" 85 "$((NOW + 4 * 24 * 60 * 60)).5"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "fractional resets_at is floored, not a crash (simmer, exit 2)" "$?" "2"
write_snapshot_aged "$WRITTEN_NOW" 85 '"soon"'
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "non-numeric resets_at -> unknown (exit 5), not a crash" "$?" "5"

write_snapshot_aged "$(date -u -d "@$((NOW - 5 * 60 * 60))" +%Y-%m-%dT%H:%M:%SZ)"
OUT=$("$REPO_ROOT/scripts/usage-governor" 2>&1)
check "snapshot written 5h ago -> used as-is (simmer, exit 2)" "$?" "2"
echo "$OUT" | grep -q "stale"
check "a fresh row is not marked stale" "$?" "1"

write_snapshot_aged "not a time"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "unreadable written_at_utc at u=85 -> stale floor, simmer (exit 2)" "$?" "2"

write_snapshot_aged "" 10 $((NOW + WEEK / 2))
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "missing written_at_utc, no throttle -> unknown (exit 5)" "$?" "5"

write_snapshot_aged "$(date -u -d "@$((NOW + 3600))" +%Y-%m-%dT%H:%M:%SZ)" 10 $((NOW + WEEK / 2))
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "written_at_utc an hour in the future, no throttle -> unknown (exit 5)" "$?" "5"


echo
echo "== scripts/usage-governor --improvement (reserve) =="
GOV="$REPO_ROOT/scripts/usage-governor"
snap() { # $1 = used, $2 = resets_at, $3 = written_at (default now)
  echo "{\"rate_limits\": {\"seven_day\": {\"used_percentage\": $1, \"resets_at\": $2}}, \"written_at_utc\": \"${3:-$WRITTEN_NOW}\"}" >"$USAGE_FILE"
}
gov() { OUT=$("$GOV" "$@" 2>&1); RC=$?; }

snap 50 $((NOW + WEEK - 3600)); gov
check "no flag, u=50 e~0 -> ahead-of-pace unchanged (exit 3)" "$RC" "3"
echo "$OUT" | grep -q "^ahead-of-pace"; check "no flag, ahead row text unchanged" "$?" "0"
snap 75 $((NOW + 4 * 86400)); gov
check "no flag, u=75 4d to reset -> simmer unchanged (exit 2)" "$RC" "2"
snap 96 $((NOW + 4 * 86400)); gov
check "no flag, u=96 -> simmer (exit 2)" "$RC" "2"

snap 75 $((NOW + 4 * 86400)); gov --improvement
check "flag, simmer day u=75 -> reserve (exit 3)" "$RC" "3"
echo "$OUT" | grep -q "^reserve: u=75% .*one bite-sized item per wake"; check "reserve row text" "$?" "0"
snap 50 $((NOW + WEEK - 3600)); gov --improvement
check "flag, ahead-of-pace u=50 e~0 -> reserve (exit 3)" "$RC" "3"
echo "$OUT" | grep -q "^reserve:"; check "ahead-of-pace reserve row text" "$?" "0"
snap 94 $((NOW + 4 * 86400)); gov --improvement
check "flag, u=94 (below ceiling) -> reserve (exit 3)" "$RC" "3"
snap 95 $((NOW + 4 * 86400)); gov --improvement
check "flag, u=95 (ceiling) -> simmer (exit 2)" "$RC" "2"
snap 96 $((NOW + 4 * 86400)); gov --improvement
check "flag, u=96 simmer day -> simmer (exit 2)" "$RC" "2"
snap 96 $((NOW + 86400)); gov --improvement
check "flag, u=96 ahead-of-pace day -> same as ordinary, ahead-of-pace (exit 3, not reserve)" "$RC" "3"
case "$OUT" in ahead-of-pace:*) R=ok ;; *) R=bad ;; esac; check "flag, u=96 ahead-of-pace prints the ordinary row" "$R" "ok"
snap 96 $((NOW + 3600)); gov --improvement
check "flag, u=96 one hour to reset, on pace -> normal like ordinary work (exit 0)" "$RC" "0"
snap 96 $((NOW + 3600)); gov
check "no flag, u=96 one hour to reset -> normal (exit 0)" "$RC" "0"
snap 10 $((NOW + WEEK / 2)); gov --improvement
check "flag, u=10 on pace -> normal (exit 0), reserve not needed" "$RC" "0"

"$REPO_ROOT/scripts/halt" "testing halt with flag" >/dev/null
snap 10 $((NOW + WEEK / 2)); gov --improvement
check "flag with HALT -> exit 1" "$RC" "1"
snap 75 $((NOW + 4 * 86400)); gov --improvement
check "flag with HALT on a simmer day -> exit 1" "$RC" "1"
gov --bogus
check "a mistyped flag with HALT still reports HALT (exit 1), not 64" "$RC" "1"
"$REPO_ROOT/scripts/halt" --off >/dev/null

STALE7=$(date -u -d "@$((NOW - 7 * 3600))" +%Y-%m-%dT%H:%M:%SZ)
snap 75 $((NOW + 4 * 86400)) "$STALE7"; gov --improvement
check "flag, stale snapshot showing simmer -> reserve (exit 3)" "$RC" "3"
echo "$OUT" | grep -q "stale"; check "stale reserve row is marked stale" "$?" "0"
snap 96 $((NOW + 4 * 86400)) "$STALE7"; gov --improvement
check "flag, stale snapshot at u=96 -> simmer (exit 2)" "$RC" "2"
snap 10 $((NOW + WEEK / 2)) "$STALE7"; gov --improvement
check "flag, stale snapshot showing no throttle -> unknown (exit 5)" "$RC" "5"
rm -f "$USAGE_FILE"; gov --improvement
check "flag, no snapshot -> unknown (exit 5)" "$RC" "5"
"$GOV" --bogus >/dev/null 2>&1
check "unknown flag is refused (exit 64)" "$?" "64"
echo
echo "== scripts/usage-snapshot =="

SNAP="$REPO_ROOT/scripts/usage-snapshot"

# The real shape: a fraction and a reset inside the coming week, read back by the governor.
rm -f "$USAGE_FILE"
RESETS_AT=$((NOW + 4 * 24 * 60 * 60))
"$SNAP" 0.85 "$RESETS_AT" >/dev/null 2>&1
check "usage-snapshot 0.85 -> written (exit 0)" "$?" "0"
check "fraction 0.85 stored as used_percentage 85" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "85"
check "resets_at stored as given" "$(jq -r '.rate_limits.seven_day.resets_at' "$USAGE_FILE")" "$RESETS_AT"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "governor reads the snapshot it wrote: u=85, 4d to reset -> simmer (exit 2)" "$?" "2"

rm -f "$USAGE_FILE"
RESETS_AT=$((NOW + WEEK / 2))
"$SNAP" 0.1 "$RESETS_AT" >/dev/null 2>&1
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "usage-snapshot 0.1, mid-week -> governor normal (exit 0)" "$?" "0"
check "no temp file left behind" "$(find "$STATE_DIR" -name '.usage.json.*' | wc -l)" "0"

# Each session sees only its own latest event. Within a week the number only rises, so an older,
# lower one from another session never replaces a higher one.
rm -f "$USAGE_FILE"
RESETS_AT=$((NOW + 4 * 24 * 60 * 60))
"$SNAP" 0.78 "$RESETS_AT" >/dev/null 2>&1
OUT=$("$SNAP" 0.60 "$RESETS_AT" 2>&1)
check "a lower number for the same week -> exit 0 (kept)" "$?" "0"
echo "$OUT" | grep -q "78% used.*kept"
check "the kept line reports the higher number and says it was kept" "$?" "0"
check "the higher number survives" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "78"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "governor still simmers after the older write (exit 2)" "$?" "2"

write_snapshot_aged "$SEVEN_HOURS_AGO" 78 "$RESETS_AT"
"$SNAP" 0.60 "$RESETS_AT" >/dev/null 2>&1
OUT=$("$REPO_ROOT/scripts/usage-governor" 2>&1)
echo "$OUT" | grep -q "stale"
check "a kept snapshot gets a fresh timestamp (governor row not stale)" "$?" "1"
check "a kept snapshot keeps its number" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "78"

"$SNAP" 0.81 "$RESETS_AT" >/dev/null 2>&1
check "a higher number for the same week replaces" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "81"

"$SNAP" 0.05 $((RESETS_AT + 86400)) >/dev/null 2>&1
check "a later reset is a new week: its lower number replaces" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "5"

# Observation time: a genuinely newer, lower reading (an early weekly reset keeps resets_at) may
# replace a higher one. Time is the event's own, never the script's clock.
T0=$((NOW - 3600))
snap_pct() { jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE"; }
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
check "an observed reading stores observed_at_epoch" "$(jq -r '.observed_at_epoch' "$USAGE_FILE")" "$T0"
"$SNAP" 0.04 "$RESETS_AT" "$((T0 + 600))" >/dev/null 2>&1
check "newer and lower, same resets_at -> replaces" "$(snap_pct)" "4"
check "the replacement stores its own observation time" "$(jq -r '.observed_at_epoch' "$USAGE_FILE")" "$((T0 + 600))"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "governor no longer throttles after the early reset (u=4 -> exit 0)" "$?" "0"

rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
"$SNAP" 0.04 "$RESETS_AT" "$((T0 - 600))" >/dev/null 2>&1
check "older and lower -> kept out" "$(snap_pct)" "78"
"$SNAP" 0.04 "$RESETS_AT" "$T0" >/dev/null 2>&1
check "same time and lower -> kept out" "$(snap_pct)" "78"
"$SNAP" 0.04 "$RESETS_AT" >/dev/null 2>&1
check "missing time and lower -> kept out" "$(snap_pct)" "78"
"$SNAP" 0.04 "$RESETS_AT" "not-a-time" >/dev/null 2>&1
check "unparseable time and lower -> kept out" "$(snap_pct)" "78"
"$SNAP" 0.04 "$RESETS_AT" "$((NOW + 86400))" >/dev/null 2>&1
check "a future time and lower -> kept out" "$(snap_pct)" "78"
check "kept readings leave the stored observation time" "$(jq -r '.observed_at_epoch' "$USAGE_FILE")" "$T0"
"$SNAP" 0.04 "$RESETS_AT" "$(date -u -d "@$((T0 + 900))" +%Y-%m-%dT%H:%M:%S.123456Z)" >/dev/null 2>&1
check "an ISO created_at that is newer and lower -> replaces" "$(snap_pct)" "4"

# A snapshot with no stored observation time (statusline.sh, older callers) is never replaced by a lower one.
write_snapshot_aged "$WRITTEN_NOW" 78 "$RESETS_AT"
"$SNAP" 0.04 "$RESETS_AT" "$((NOW - 60))" >/dev/null 2>&1
check "stored snapshot without a time keeps the higher one" "$(snap_pct)" "78"

# A new resets_at behaves as before, with or without a time.
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
"$SNAP" 0.05 $((RESETS_AT + 86400)) "$((T0 - 600))" >/dev/null 2>&1
check "a later reset is a new week even with an older time: replaces" "$(snap_pct)" "5"
BEFORE=$(cat "$USAGE_FILE")
"$SNAP" 0.99 "$RESETS_AT" "$((T0 + 600))" >/dev/null 2>&1
check "an earlier reset with a time is still refused (exit 2)" "$?" "2"
check "an earlier-week refusal with a time left the snapshot alone" "$(cat "$USAGE_FILE")" "$BEFORE"
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
"$SNAP" 0.90 "$RESETS_AT" "$((T0 - 600))" >/dev/null 2>&1
check "a higher but strictly older reading is kept out" "$(snap_pct)" "78"
check "the kept-out older reading leaves the stored time" "$(jq -r '.observed_at_epoch' "$USAGE_FILE")" "$T0"
"$SNAP" 0.90 "$RESETS_AT" "$((T0 + 60))" >/dev/null 2>&1
check "a higher and newer reading replaces" "$(snap_pct)" "90"

# Review reproduction: a higher reading with no time stores no time, so a later lower one cannot replace it.
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
"$SNAP" 0.90 "$RESETS_AT" >/dev/null 2>&1
check "a higher reading with no time replaces" "$(snap_pct)" "90"
check "and stores no observed time (it does not inherit the old one)" "$(jq -r '.observed_at_epoch // "none"' "$USAGE_FILE")" "none"
"$SNAP" 0.80 "$RESETS_AT" "$((T0 + 60))" >/dev/null 2>&1
check "a later lower timed reading cannot replace an untimed higher one" "$(snap_pct)" "90"
"$SNAP" 0.95 "$RESETS_AT" "not-a-time" >/dev/null 2>&1
check "a higher reading with an unparseable time stores no time" "$(jq -r '.observed_at_epoch // "none"' "$USAGE_FILE")" "none"

# An equal number never attaches or changes a time.
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" >/dev/null 2>&1
"$SNAP" 0.78 "$RESETS_AT" "$T0" >/dev/null 2>&1
check "an equal-number timed reading attaches no time" "$(jq -r '.observed_at_epoch // "none"' "$USAGE_FILE")" "none"
rm -f "$USAGE_FILE"
"$SNAP" 0.5 "$RESETS_AT" "$((NOW - 300))" >/dev/null 2>&1
"$SNAP" 0.5 "$RESETS_AT" "$((NOW - 10))" >/dev/null 2>&1
check "an equal-number newer reading advances the stored time" "$(jq -r '.observed_at_epoch' "$USAGE_FILE")" "$((NOW - 10))"
"$SNAP" 0.1 "$RESETS_AT" "$((NOW - 100))" >/dev/null 2>&1
check "a lower reading dated between the two stays out (review reproduction)" "$(snap_pct)" "50"

# Malformed ISO offsets count as missing. Each time below is about 1 minute ago in UTC once its
# offset is applied, so if the offset were accepted the lower reading would replace the stored one;
# only the range check keeps it out.
for BAD_OFFSET in "-05:99" "+05:61" "+24:00"; do
  SIGN="${BAD_OFFSET:0:1}"; OH="${BAD_OFFSET:1:2}"; OM="${BAD_OFFSET:4:2}"
  # local wall time = UTC now-60s shifted by the offset (minutes capped at 59 for the shift)
  SHIFT=$(( (10#$OH * 60 + 10#$OM) * 60 ))
  [ "$SIGN" = "-" ] && LOCAL=$((NOW - 60 - SHIFT)) || LOCAL=$((NOW - 60 + SHIFT))
  BAD="$(date -u -d "@$LOCAL" +%Y-%m-%dT%H:%M:%S)$BAD_OFFSET"
  rm -f "$USAGE_FILE"
  "$SNAP" 0.78 "$RESETS_AT" "$((NOW - 7200))" >/dev/null 2>&1
  "$SNAP" 0.04 "$RESETS_AT" "$BAD" >/dev/null 2>&1
  check "offset in '$BAD' counts as missing: lower kept out" "$(snap_pct)" "78"
done
rm -f "$USAGE_FILE"
"$SNAP" 0.78 "$RESETS_AT" "$((NOW - 7200))" >/dev/null 2>&1
"$SNAP" 0.04 "$RESETS_AT" "$(date -u -d "@$((NOW - 60))" +%Y-%m-%dT%H:%M:%S+00:00)" >/dev/null 2>&1
check "a valid +00:00 offset still parses: newer and lower replaces" "$(snap_pct)" "4"

rm -f "$USAGE_FILE"
"$SNAP" 0.05 $((RESETS_AT + 86400)) >/dev/null 2>&1
BEFORE=$(cat "$USAGE_FILE")
"$SNAP" 0.99 "$RESETS_AT" >/dev/null 2>&1
check "a reset earlier than the snapshot's -> refused (exit 2)" "$?" "2"
check "the earlier-week refusal left the snapshot alone" "$(cat "$USAGE_FILE")" "$BEFORE"

write_snapshot_aged "$WRITTEN_NOW" 99 $((NOW + 30 * 24 * 60 * 60))
"$SNAP" 0.2 "$RESETS_AT" >/dev/null 2>&1
check "a snapshot with an impossible reset (30d ahead) is replaced" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "20"

echo "not json" >"$USAGE_FILE"
"$SNAP" 0.2 "$RESETS_AT" >/dev/null 2>&1
check "an unreadable snapshot is replaced" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "20"

echo
echo "== scripts/statusline.sh =="

# The terminal writer must not replace a good snapshot with one the governor can't use.
rm -f "$USAGE_FILE"
"$SNAP" 0.2 "$RESETS_AT" >/dev/null 2>&1
BEFORE=$(cat "$USAGE_FILE")
echo '{"rate_limits": {"five_hour": {"used_percentage": 3, "resets_at": 1}}}' | bash "$REPO_ROOT/scripts/statusline.sh" >/dev/null 2>&1
check "status line input without seven_day leaves the snapshot alone" "$(cat "$USAGE_FILE")" "$BEFORE"
echo "{\"rate_limits\": {\"seven_day\": {\"used_percentage\": 33, \"resets_at\": $RESETS_AT}}}" | bash "$REPO_ROOT/scripts/statusline.sh" >/dev/null 2>&1
check "status line input with seven_day writes it" "$(jq -r '.rate_limits.seven_day.used_percentage' "$USAGE_FILE")" "33"
"$REPO_ROOT/scripts/usage-governor" >/dev/null 2>&1
check "governor reads the status line's snapshot (u=33, e~43 -> normal, exit 0)" "$?" "0"

echo
echo "== scripts/usage-snapshot: refusals =="

# Refusals leave the last good snapshot alone.
BEFORE=$(cat "$USAGE_FILE")
"$SNAP" 42 "$RESETS_AT" >/dev/null 2>&1
check "a percentage (42) instead of a fraction -> refused (exit 2)" "$?" "2"
"$SNAP" 0.42 $((NOW - 60)) >/dev/null 2>&1
check "resets_at in the past -> refused (exit 2)" "$?" "2"
"$SNAP" 0.42 $((NOW + WEEK + 7200)) >/dev/null 2>&1
check "resets_at more than 7 days ahead -> refused (exit 2)" "$?" "2"
"$SNAP" "0.42; touch $TEST_HOME/injected" "$RESETS_AT" >/dev/null 2>&1
check "non-numeric utilization -> refused (exit 2)" "$?" "2"
[ ! -e "$TEST_HOME/injected" ]
check "a hostile utilization string is never run" "$?" "0"
"$SNAP" 0.42 "soon" >/dev/null 2>&1
check "non-numeric resets_at -> refused (exit 2)" "$?" "2"
"$SNAP" 0.42 >/dev/null 2>&1
check "missing argument -> refused (exit 2)" "$?" "2"
check "refusals did not touch the snapshot" "$(cat "$USAGE_FILE")" "$BEFORE"

echo
echo "== hooks/halt-guard.sh =="

HOOK="$REPO_ROOT/hooks/halt-guard.sh"
FAKE_TRANSCRIPT="$TEST_HOME/transcript.jsonl"

write_transcript() {
  # $1 = origin kind for the latest user turn ("" to omit the origin field entirely)
  local kind="$1"
  {
    echo '{"message": {"role": "assistant", "content": "hi"}}'
    if [ -n "$kind" ]; then
      echo "{\"message\": {\"role\": \"user\", \"content\": \"go\"}, \"origin\": {\"kind\": \"$kind\"}}"
    else
      echo '{"message": {"role": "user", "content": "go"}}'
    fi
  } >"$FAKE_TRANSCRIPT"
}

write_multi_tool_transcript() {
  # $1 = origin kind for the turn-starting message. Models a realistic turn that has already
  # made several tool calls before the one this hook is now gating: each tool call's result
  # comes back as its own role=="user" record with tool_result content and no origin field —
  # the record the hook must walk past to find the message that actually started the turn.
  local kind="$1"
  {
    echo "{\"message\": {\"role\": \"user\", \"content\": \"go\"}, \"origin\": {\"kind\": \"$kind\"}}"
    echo '{"message": {"role": "assistant", "content": [{"type": "tool_use", "name": "Bash", "input": {}}]}}'
    echo '{"message": {"role": "user", "content": [{"type": "tool_result", "content": "ok"}]}}'
    echo '{"message": {"role": "assistant", "content": [{"type": "tool_use", "name": "Read", "input": {}}]}}'
    echo '{"message": {"role": "user", "content": [{"type": "tool_result", "content": "ok"}]}}'
    echo '{"message": {"role": "assistant", "content": [{"type": "tool_use", "name": "Edit", "input": {}}]}}'
    echo '{"message": {"role": "user", "content": [{"type": "tool_result", "content": "ok"}]}}'
  } >"$FAKE_TRANSCRIPT"
}

write_skill_invocation_transcript() {
  # $1 = origin kind for the turn-starting message. Models a turn that invokes a skill: the
  # turn-starting record carries the origin, but the skill's own expansion body lands as a
  # separate role=="user" record with isMeta true and no origin, followed by ordinary
  # tool_result records from running the skill. The hook must walk past both kinds to reach
  # the turn-starting record.
  local kind="$1"
  {
    echo "{\"message\": {\"role\": \"user\", \"content\": \"go\"}, \"origin\": {\"kind\": \"$kind\"}}"
    echo '{"message": {"role": "assistant", "content": [{"type": "tool_use", "name": "Skill", "input": {"skill": "x"}}]}}'
    echo '{"message": {"role": "user", "content": "Base directory for this skill: /some/path"}, "isMeta": true}'
    echo '{"message": {"role": "assistant", "content": [{"type": "tool_use", "name": "Bash", "input": {}}]}}'
    echo '{"message": {"role": "user", "content": [{"type": "tool_result", "content": "ok"}]}}'
  } >"$FAKE_TRANSCRIPT"
}

hook_decision() {
  # Prints "allow" (no output / empty) or the permissionDecision value.
  local input="$1"
  local out
  out=$(echo "$input" | bash "$HOOK" 2>/dev/null)
  if [ -z "$out" ]; then
    echo "allow"
  else
    echo "$out" | jq -r '.hookSpecificOutput.permissionDecision // "allow"' 2>/dev/null
  fi
}

# No HALT at all: must always allow, must never even look at the transcript.
rm -f "$STATE_DIR/HALT"
write_transcript "human"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "no HALT -> allow" "$DEC" "allow"

"$REPO_ROOT/scripts/halt" "guard test" >/dev/null

# HALT + scheduled job marker -> always deny, regardless of transcript.
write_transcript "human"
DEC=$(TRELLIS_CRON_JOB=dream hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + TRELLIS_CRON_JOB set (even human-looking transcript) -> deny" "$DEC" "deny"

# HALT + interactive, origin human -> allow (never blocks the user).
write_transcript "human"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + origin human -> allow" "$DEC" "allow"

# HALT + interactive, origin non-human (wake/tap/scheduled prompt) -> deny.
write_transcript "auto"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + origin auto (self-initiated) -> deny" "$DEC" "deny"

# HALT + interactive, no origin field at all / no transcript -> fail open (documented limitation).
write_transcript ""
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + no origin field -> allow (fail open, documented limitation)" "$DEC" "allow"

DEC=$(hook_decision "{\"transcript_path\": \"/no/such/file.jsonl\"}")
check "HALT + missing transcript -> allow (fail open)" "$DEC" "allow"

# Realistic multi-tool-call turn: several tool_use/tool_result pairs already happened this
# turn before the call this hook is now gating. The hook must walk past all of those
# tool_result records (role=="user", no origin) to reach the message that started the turn.
write_multi_tool_transcript "human"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + multi-tool-call human turn -> allow (not fooled by tool_result records)" "$DEC" "allow"

write_multi_tool_transcript "auto"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + multi-tool-call self-initiated turn -> deny (not fooled by tool_result records)" "$DEC" "deny"

# Skill invocation inside the turn: an isMeta expansion record (no origin) plus a tool_result,
# both of which must be skipped to reach the turn-starting record.
write_skill_invocation_transcript "human"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + human turn invoking a skill -> allow (not fooled by isMeta skill expansion)" "$DEC" "allow"

write_skill_invocation_transcript "peer"
DEC=$(hook_decision "{\"transcript_path\": \"$FAKE_TRANSCRIPT\"}")
check "HALT + peer-originated turn invoking a skill -> deny (not fooled by isMeta skill expansion)" "$DEC" "deny"

"$REPO_ROOT/scripts/halt" --off >/dev/null

echo
echo "== hooks/halt-guard.sh: deny() must not fail open if jq is unavailable =="

"$REPO_ROOT/scripts/halt" "jq-missing test" >/dev/null

# A PATH with no jq on it at all (a plain empty-ish bin dir), to force deny()'s jq call to fail.
NO_JQ_DIR="$TEST_HOME/no-jq-bin"
mkdir -p "$NO_JQ_DIR"
for tool in bash cat grep sed head python3 tail tac date mkdir rm mv; do
  real="$(command -v "$tool" 2>/dev/null)"
  [ -n "$real" ] && ln -sf "$real" "$NO_JQ_DIR/$tool"
done

OUT=$(echo '{}' | TRELLIS_CRON_JOB=dream PATH="$NO_JQ_DIR" bash "$HOOK" 2>/tmp/halt-guard-no-jq-stderr.$$)
RC=$?
STDERR_MSG=$(cat "/tmp/halt-guard-no-jq-stderr.$$" 2>/dev/null)
rm -f "/tmp/halt-guard-no-jq-stderr.$$"
check "jq missing: no stdout JSON (nothing to fall through on)" "$OUT" ""
check "jq missing: exit code is 2 (blocking error, not a silent allow)" "$RC" "2"
echo "$STDERR_MSG" | grep -q "HALT is active"
check "jq missing: stderr still carries the deny reason" "$?" "0"

"$REPO_ROOT/scripts/halt" --off >/dev/null

echo
echo "== Summary: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
