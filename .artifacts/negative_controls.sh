#!/usr/bin/env bash
# Negative controls for scripts/validate_convergence_plan.py.
# A validator that passes everything is not a control, so each control must
# fail with its documented exit code. All mutation happens on a disposable
# REPO_ROOT copy; the real tree and the real approved snapshot are never touched.
set -u
cd "$(dirname "$0")/.."
REAL=$(pwd)

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
mkdir -p "$REPO/supabase/contract" "$REPO/scripts"
cp -a supabase/migrations "$REPO/supabase/migrations"
cp scripts/validate_convergence_plan.py "$REPO/scripts/"

PASS=0; FAIL=0
expect() { # expect <label> <expected> <actual>
  if [ "$3" = "$2" ]; then printf 'ok    %s (exit %s)\n' "$1" "$3"; PASS=$((PASS+1));
  else printf 'FAIL  %s (want %s, got %s)\n' "$1" "$2" "$3"; FAIL=$((FAIL+1)); fi
}
v() { REPO_ROOT="$REPO" python3 "$REPO/scripts/validate_convergence_plan.py" "$@" >/dev/null 2>&1; echo $?; }
reset() {
  cp "$REAL/supabase/contract/convergence_plan.json" "$REPO/supabase/contract/convergence_plan.json"
  cp "$REAL/supabase/contract/convergence_plan.approved.json" "$REPO/supabase/contract/convergence_plan.approved.json"
  cp -a "$REAL/supabase/migrations/." "$REPO/supabase/migrations/"
}
edit_plan() { python3 - "$REPO/supabase/contract/convergence_plan.json" "$@" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
op = sys.argv[2]
s = p['reviewed_apply_set']
if op == 'reverse':     p['reviewed_apply_set'] = list(reversed(s))
elif op == 'drop':      p['reviewed_apply_set'] = s[1:]
elif op == 'append':    p['reviewed_apply_set'] = s + ['20200101000000_unapproved_extra.sql']
elif op == 'dup':       p['reviewed_apply_set'] = [s[0], s[0]]
elif op == 'traversal': p['reviewed_apply_set'] = ['../etc/passwd']
json.dump(p, open(sys.argv[1], 'w'), indent=2)
PY
}

echo "-- positive control (unmutated fixtures) --"
reset; expect "positive control: valid pinned set" 0 "$(v)"

echo "-- control 1: reorder the reviewed set (same members, different order) --"
reset; edit_plan reverse; expect "reordered reviewed set rejected" 5 "$(v)"

echo "-- control 2: drop one entry from the reviewed set --"
reset; edit_plan drop; expect "dropped entry rejected" 5 "$(v)"

echo "-- control 3: append an unapproved entry --"
reset; edit_plan append; expect "unapproved entry rejected" 5 "$(v)"

echo "-- control 4: mutate on-disk migration content after review --"
reset
first=$(python3 -c "import json;print(json.load(open('$REAL/supabase/contract/convergence_plan.approved.json'))['reviewed_apply_set'][0])")
printf '\n-- tampered after review --\n' >> "$REPO/supabase/migrations/$first"
expect "tampered migration content rejected" 8 "$(v)"

echo "-- control 5: delete a named migration file --"
reset; rm -f "$REPO/supabase/migrations/$first"
expect "missing migration file rejected" 7 "$(v)"

echo "-- control 6: mutate the approved sha256 --"
reset
python3 - "$REPO/supabase/contract/convergence_plan.approved.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
k = next(iter(p['migration_sha256']))
p['migration_sha256'][k] = 'deadbeef' * 8
json.dump(p, open(sys.argv[1], 'w'), indent=2)
PY
expect "mutated approved hash rejected" 8 "$(v)"

echo "-- control 7: unparseable plan --"
reset; printf '{ this is not json' > "$REPO/supabase/contract/convergence_plan.json"
expect "unparseable plan rejected" 2 "$(v)"

echo "-- control 8: duplicate entries --"
reset; edit_plan dup; expect "duplicate entries rejected" 4 "$(v)"

echo "-- control 9: path traversal entry --"
reset; edit_plan traversal; expect "path traversal entry rejected" 9 "$(v)"

echo "-- restore and re-run positive control --"
reset; expect "restored fixtures pass again" 0 "$(v)"

echo
printf 'controls passed: %s | failed: %s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
