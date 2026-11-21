#!/usr/bin/env bash
# test_convergence_guards.sh — controlled fixtures proving the convergence path
# FAILS CLOSED. Disposable temp copies only; never touches the real plan or a
# database.
#
# Covers the owner-mandated failure modes:
#   - JSON parse failure            -> nonzero (was: "Nothing to apply", exit 0)
#   - missing/malformed reviewed set-> nonzero
#   - empty set without live proof  -> nonzero
#   - empty set with live proof     -> 0 (converged)
#   - duplicate migration entries   -> nonzero
#   - unexpected/unapproved entry   -> nonzero (differs from approved snapshot)
#   - entry dropped from the set    -> nonzero (differs from approved snapshot)
#   - entries reordered after review-> nonzero (order is part of the approval)
#   - missing migration file        -> nonzero
#   - sha256 changed after review   -> nonzero
#   - migration file edited after review -> nonzero (hash re-read from disk)
#   - missing SUPABASE_DB_URL       -> nonzero, before any connection
#   - missing backup acknowledgement-> nonzero, before any connection
#   - --dry-run                     -> read-only, exit 0
#
# Usage: bash scripts/test_convergence_guards.sh
set -u
cd "$(dirname "$0")/.."

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }
# expect_code <label> <expected> <actual>
expect_code() { if [ "$3" = "$2" ]; then ok "$1 (exit $3)"; else bad "$1 (expected $2, got $3)"; fi; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Work on a throwaway copy of the three files the validator reads so the real
# repo is never mutated.
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
cp scripts/validate_convergence_plan.py "$TMP/validate.py"

run_validator() { # uses $TMP overrides via env
  REPO_ROOT="$PWD" PLAN_FILE="$TMP/plan.json" APPROVED_FILE="$TMP/approved.json" python3 "$TMP/validate.py" "$@" >/dev/null 2>&1
}
run_validator_root() { # $1 = alternate REPO_ROOT (its own supabase/migrations)
  local root="$1"; shift
  REPO_ROOT="$root" PLAN_FILE="$TMP/plan.json" APPROVED_FILE="$TMP/approved.json" python3 "$TMP/validate.py" "$@" >/dev/null 2>&1
}

echo "-- validator: fail-closed modes --"

# 1. JSON parse failure
printf '{ this is not json' > "$TMP/plan.json"
run_validator; expect_code "unparseable plan" 2 $?

# 2. missing reviewed_apply_set
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p.pop('reviewed_apply_set',None); p.pop('apply_set',None)
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "no reviewed_apply_set" 3 $?

# 3. wrong type
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=42
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "reviewed_apply_set wrong type" 3 $?

# 4. empty set without --verify-live
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "empty set without live proof" 10 $?

# 5. empty set with --verify-live, but live probe cannot run (no creds)
run_validator --verify-live; expect_code "empty set, live proof unavailable" 10 $?

# 6. duplicates
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['a.sql','a.sql']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "duplicate entries" 4 $?

# 7. not a .sql basename
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['../etc/passwd']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "path traversal entry" 9 $?

# 8. differs from approved snapshot
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['20200101000000_evil.sql']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "unapproved entry" 5 $?

# 9. approved snapshot missing
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
rm -f "$TMP/approved.json"
run_validator; expect_code "approved snapshot missing" 6 $?

# 10. sha256 changed after review (restore plan + approved, corrupt a migration hash)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
python3 - "$TMP/approved.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1]))
k=next(iter(p['migration_sha256']))
p['migration_sha256'][k]='deadbeef'*8
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "migration hash changed after review" 8 $?

# 10b. an entry dropped from the reviewed set (subset of the approved set)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=p['reviewed_apply_set'][1:]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "entry dropped from reviewed set" 5 $?

# 10c. same entries, order swapped (apply order is part of the approval)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); s=p['reviewed_apply_set']; s[0],s[1]=s[1],s[0]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "entries reordered after review" 5 $?

# 10d. a migration file's CONTENT changed after review (hash re-read from disk)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
mkdir -p "$TMP/repo/supabase"
cp -r supabase/migrations "$TMP/repo/supabase/migrations"
TAMPERED=$(python3 -c "import json;print(json.load(open('supabase/contract/convergence_plan.approved.json'))['reviewed_apply_set'][0])")
printf '\n-- edited after review\n' >> "$TMP/repo/supabase/migrations/$TAMPERED"
run_validator_root "$TMP/repo"; expect_code "migration file edited after review" 8 $?

# 10e. a migration named by the reviewed set is absent from the tree
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
rm -rf "$TMP/repo/supabase/migrations"
cp -r supabase/migrations "$TMP/repo/supabase/migrations"
rm -f "$TMP/repo/supabase/migrations/$TAMPERED"
run_validator_root "$TMP/repo"; expect_code "migration missing from tree" 7 $?

# 11. happy path
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
run_validator; expect_code "valid pinned set" 0 $?

echo "-- apply script: guard rails (no database contact) --"

# 12. missing SUPABASE_DB_URL -> nonzero from validator preflight OR guard
out=$(env -u SUPABASE_DB_URL bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_code "no SUPABASE_DB_URL" 2 $rc

# 13. with URL but no BACKUP_CONFIRMED -> exit 3
out=$(SUPABASE_DB_URL="postgresql://u:p@127.0.0.1:1/db" bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_code "no backup acknowledgement" 3 $rc
if printf '%s' "$out" | grep -q "postgresql://"; then bad "connection string leaked into output"; else ok "connection string not echoed"; fi

# 14. dry-run is read-only and exits 0
out=$(bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "dry run" 0 $rc
printf '%s' "$out" | grep -q "DRY RUN" && ok "dry run says nothing applied" || bad "dry run message missing"
[ -f supabase/convergence_apply_ledger.txt ] && bad "dry run wrote a ledger" || ok "dry run wrote no ledger"

echo "-- planner: refuses to overwrite a reviewed plan from placeholder/empty input --"

# 15. placeholder reports -> exit 2, plan untouched
mkdir -p "$TMP/placeholders"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$TMP/placeholders/vr.json"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$TMP/placeholders/cd.json"
printf '%s' '{"reviewed_apply_set":["SENTINEL.sql"]}' > "$TMP/placeholders/out.json"
cp "$TMP/placeholders/out.json" "$TMP/placeholders/out.before"
CONV_VERIFY="$TMP/placeholders/vr.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out.json" python3 scripts/plan_migration_convergence.py >/dev/null 2>&1
expect_code "planner refuses placeholder reports" 2 $?
diff -q "$TMP/placeholders/out.before" "$TMP/placeholders/out.json" >/dev/null 2>&1 \
  && ok "placeholder refusal left the plan untouched" || bad "placeholder refusal overwrote the plan"

# 16. real target but empty drift -> exit 1, plan untouched
printf '%s' '{"target":"https://real.supabase.co","summary":{"missing":0},"missing_objects":[]}' > "$TMP/placeholders/vr.json"
printf '%s' '{"target":"https://real.supabase.co","summary":{"drift":0},"column_drift":[]}' > "$TMP/placeholders/cd.json"
CONV_VERIFY="$TMP/placeholders/vr.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out.json" python3 scripts/plan_migration_convergence.py >/dev/null 2>&1
expect_code "planner refuses an empty derived plan" 1 $?
diff -q "$TMP/placeholders/out.before" "$TMP/placeholders/out.json" >/dev/null 2>&1 \
  && ok "empty-plan refusal left the plan untouched" || bad "empty-plan refusal overwrote the plan"

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
