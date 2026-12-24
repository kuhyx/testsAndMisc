#!/bin/bash
# Behaviour tests for the i3blocks tutor block: today's credited
# minutes against earned_time's ask, the per-day ask cache, the hidden
# met-ask state, another PC's share, the unreadable-ledger and no-ask warnings
# and the click.
# The ledger is a fixture, run.sh and python are stubs (the python stub
# prints $STUB_ASK, or fails when it is empty), so nothing reads the real
# ledger or key and no tutor or browser is ever started.
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)
BLOCK="$REPO_DIR/i3blocks/tutor.sh"
TMP_DIR=$(mktemp -d)

cleanup() {
	rm -rf "$TMP_DIR"
}
trap cleanup EXIT

fail() {
	printf 'FAIL: %s\n' "$1" >&2
	exit 1
}

assert_eq() {
	local expected=$1
	local actual=$2
	local context=$3
	if [[ "$expected" != "$actual" ]]; then
		fail "$context (expected '$expected', actual '$actual')"
	fi
}

printf '{}' | jq -e . >/dev/null 2>&1 ||
	fail 'a working jq is required for the tutor block tests (pacman -S jq)'

BIN_DIR="$TMP_DIR/bin"
mkdir -p "$BIN_DIR"
cat >"$BIN_DIR/run.sh" <<STUB
#!/bin/bash
echo clicked >>"$TMP_DIR/clicks"
STUB
chmod +x "$BIN_DIR/run.sh"
# The python stub records each call, so the tests see the cache work.
cat >"$BIN_DIR/python" <<STUB
#!/bin/bash
echo call >>"$TMP_DIR/python_calls"
[[ -n \${STUB_ASK:-} ]] || exit 1
echo "\$STUB_ASK 60"
STUB
chmod +x "$BIN_DIR/python"
CACHE="$TMP_DIR/target-cache"
STUB_ASK=60

LEDGER="$TMP_DIR/ledger.json"
SHARED="$TMP_DIR/gate_facts.json"

TODAY=$(date +%Y-%m-%d)
YESTERDAY=$(date -d yesterday +%Y-%m-%d)

# ledger <day:kind[:minutes]>...  (writes {"entries":[...]}; no minutes = legacy row)
ledger() {
	local rows=()
	local spec
	for spec in "$@"; do
		local day kind minutes
		IFS=: read -r day kind minutes <<<"$spec"
		rows+=("$(jq -n --arg day "$day" --arg kind "$kind" --arg m "$minutes" \
			'{day: $day, kind: $kind} + (if $m == "" then {} else {detail: {minutes: ($m | tonumber)}} end)')")
	done
	printf '%s\n' "${rows[@]}" | jq -s '{entries: .}' >"$LEDGER"
}

run_block() {
	TUTOR_LEDGER="$LEDGER" TUTOR_RUN="$BIN_DIR/run.sh" \
		TUTOR_PYTHON="$BIN_DIR/python" TUTOR_TARGET_CACHE="$CACHE" \
		TUTOR_LEDGER_KEY="$TMP_DIR/no.key" STUB_ASK="$STUB_ASK" \
		TUTOR_SHARED="$SHARED" \
		bash "$BLOCK"
}

line() {
	sed -n "${1}p" <<<"$2"
}

printf 'Checking tutor block states...\n'

rm -f "$LEDGER"
out=$(run_block)
assert_eq '⚙ tutor 0/60' "$(line 1 "$out")" 'no ledger is 0/60'
assert_eq '⚙ 0/60' "$(line 2 "$out")" 'no ledger short text'
assert_eq '#F1FA8C' "$(line 3 "$out")" 'progress is yellow'

ledger "$TODAY:credit:3" "$TODAY:credit:1" "$YESTERDAY:credit:50"
out=$(run_block)
assert_eq '⚙ tutor 4/60' "$(line 1 "$out")" 'sums only today'
assert_eq '⚙ 4/60' "$(line 2 "$out")" 'short text'

ledger "$TODAY:credit" "$TODAY:credit:2"
assert_eq '⚙ tutor 17/60' "$(line 1 "$(run_block)")" 'legacy row counts 15'

ledger "$TODAY:credit:5" "$TODAY:debit:9"
assert_eq '⚙ tutor 5/60' "$(line 1 "$(run_block)")" 'only credit rows count'

ledger "$TODAY:credit:59" "$TODAY:credit:1"
out=$(run_block)
assert_eq '' "$(line 1 "$out")" '60/60 hides the block'
assert_eq '' "$(line 2 "$out")" '60/60 short text hidden'

printf 'Checking the ask comes from earned_time, once a day...\n'

rm -f "$CACHE" "$TMP_DIR/python_calls"
STUB_ASK=43
ledger "$TODAY:credit:3"
assert_eq '⚙ tutor 3/43' "$(line 1 "$(run_block)")" 'the ask is earned_time'"'"'s'
assert_eq "$TODAY 43 60" "$(cat "$CACHE")" 'the ask is cached for today'
STUB_ASK=99
assert_eq '⚙ tutor 3/43' "$(line 1 "$(run_block)")" 'today reads the cache'
assert_eq 1 "$(wc -l <"$TMP_DIR/python_calls")" 'one python call a day'

printf '%s 43 60\n' "$YESTERDAY" >"$CACHE"
assert_eq '⚙ tutor 3/99' "$(line 1 "$(run_block)")" 'a stale cache is asked again'

printf '%s 43\n' "$TODAY" >"$CACHE"
assert_eq '⚙ tutor 3/99' "$(line 1 "$(run_block)")" 'a cache without units is asked again'

printf 'Checking what another PC earned...\n'

# shared <day:units>...  (one PC each, as screen-locker writes them)
shared() {
	local spec
	for spec in "$@"; do
		jq -n --arg day "${spec%%:*}" --argjson units "${spec##*:}" \
			'{day: $day, gates: {tutor: {answer: $units}}}'
	done | jq -s '{devices: (to_entries | map({key: "pc\(.key)", value: .value}) | from_entries)}' >"$SHARED"
}

rm -f "$CACHE"
STUB_ASK=47
ledger "$YESTERDAY:credit:50"
shared "$TODAY:24" "$TODAY:5"
out=$(run_block)
assert_eq '⚙ tutor 40%' "$(line 1 "$out")" 'the most another PC earned'
assert_eq '⚙ 40%' "$(line 2 "$out")" 'share short text'
assert_eq '#F1FA8C' "$(line 3 "$out")" 'share is yellow'

shared "$TODAY:60"
assert_eq '' "$(line 1 "$(run_block)")" 'a full reward elsewhere hides the block'

shared "$YESTERDAY:60"
assert_eq '⚙ tutor 0/47' "$(line 1 "$(run_block)")" 'yesterday elsewhere does not count'

rm -f "$CACHE"
STUB_ASK=22
ledger "$TODAY:credit:9"
shared "$TODAY:24"
assert_eq '⚙ tutor 9/22' "$(line 1 "$(run_block)")" 'the same amount shows minutes'

printf '{"devices": {"pc": {"day": "%s", "gates": {"cs2": {"answer": 45}}}}}' "$TODAY" >"$SHARED"
assert_eq '⚙ tutor 9/22' "$(line 1 "$(run_block)")" 'a PC without a tutor'

printf '{' >"$SHARED"
out=$(run_block 2>"$TMP_DIR/stderr")
assert_eq '⚙ tutor 9/22' "$(line 1 "$out")" 'an unreadable share keeps the minutes'
grep -q 'cannot read' "$TMP_DIR/stderr" || fail 'an unreadable share is reported'
rm -f "$SHARED"

printf 'Checking failure states are never blank or green...\n'

rm -f "$CACHE"
STUB_ASK=
ledger "$TODAY:credit:60"
out=$(run_block)
assert_eq '⚙ tutor 60/? (no quota)' "$(line 1 "$out")" 'no ask never hides'
assert_eq '#FFB86C' "$(line 3 "$out")" 'no ask is orange'
[[ ! -e "$CACHE" ]] || fail 'a failed ask is not cached'

printf '{' >"$LEDGER"
out=$(run_block)
assert_eq '⚙ tutor: ledger unreadable' "$(line 1 "$out")" 'unreadable text'
assert_eq '#FFB86C' "$(line 3 "$out")" 'unreadable is orange'

printf 'Checking a click runs run.sh...\n'

ledger "$TODAY:credit"
BLOCK_BUTTON=1 run_block >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
	[[ -s "$TMP_DIR/clicks" ]] && break
	sleep 0.1
done
assert_eq 'clicked' "$(cat "$TMP_DIR/clicks" 2>/dev/null)" 'click runs run.sh'

printf 'tutor block: all checks passed\n'
