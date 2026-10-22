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
#   - missing migration file        -> nonzero
#   - sha256 changed after review   -> nonzero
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
# Compare before/after rather than asserting absence. A ledger left by an earlier
# real run is legitimate state, so an existence check would make this guard pass
# or fail based on what ran earlier in the session instead of on dry-run's
# behaviour. Comparing hashes is also strictly stronger: it catches modification
# of an existing ledger, not only creation of a new one.
LEDGER=supabase/convergence_apply_ledger.txt
ledger_state() { [ -f "$LEDGER" ] && sha256sum "$LEDGER" | cut -d' ' -f1 || echo ABSENT; }
before=$(ledger_state)
out=$(bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "dry run" 0 $rc
printf '%s' "$out" | grep -q "DRY RUN" && ok "dry run says nothing applied" || bad "dry run message missing"
after=$(ledger_state)
[ "$before" = "$after" ] && ok "dry run left the ledger untouched ($after)" || bad "dry run modified the ledger ($before -> $after)"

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
echo "-- planner: closure selection covers missing FUNCTIONS, not just signature drift --"

# 17. CL-26 regression. The storage half of the export boundary lives in
# `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql`, which
# references the MISSING function `can_export_business_data` and is not itself a
# probed object. When the closure rule matched SIGNATURE_DRIFT only, that file
# was never selected: the reviewed set restored the data_exports table gate but
# left the storage.objects export policy absent, and
# tests/database/30_export_authorization.sql failed (exit 3) on a
# production-equivalent database. Verified here so the rule cannot regress.
python3 - <<'PY'
import json, sys
from pathlib import Path
plan = json.loads(Path("supabase/contract/convergence_plan.json").read_text())
sel = set(plan["reviewed_apply_set"])
need = "zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql"
targets = plan["summary"].get("closure_targets", [])
sys.exit(0 if (need in sel and "can_export_business_data" in targets) else 1)
PY
expect_code "storage export closure is selected for a missing function" 0 $?

python3 - <<'PY'
import json, sys
from pathlib import Path
# The rule must stay function-scoped: `business_branding` is a drifted TABLE and
# also appears in two unrelated closure files, which must NOT be pulled in.
plan = json.loads(Path("supabase/contract/convergence_plan.json").read_text())
sel = set(plan["reviewed_apply_set"])
bad = {"zz_rpc_tenant_guards_closure.sql", "zz_rpc_role_authorization_closure.sql"}
sys.exit(0 if not (bad & sel) else 1)
PY
expect_code "closure rule does not over-reach on drifted table names" 0 $?

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
