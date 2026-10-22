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

# Build a valid, self-consistent approved plan: the real one plus the
# security-critical repair migrations. The apply-script fixtures below need a
# plan that passes validation, and the real repo plan is deliberately rejected
# as stale until it is regenerated and re-approved.
build_valid_plan() {
  python3 - "$TMP/valid_plan.json" "$TMP/valid_approved.json" <<'PYEOF'
import hashlib, json, sys
from pathlib import Path

sys.path.insert(0, "scripts")
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS as repairs

plan_out, approved_out = sys.argv[1], sys.argv[2]
root = Path("supabase/migrations")
approved = json.load(open("supabase/contract/convergence_plan.approved.json"))
for m in repairs:
    approved["reviewed_apply_set"].append(m)
    approved["migration_sha256"][m] = hashlib.sha256((root / m).read_bytes()).hexdigest()
json.dump(approved, open(approved_out, "w"))
json.dump({"reviewed_apply_set": approved["reviewed_apply_set"]}, open(plan_out, "w"))
PYEOF
}
build_valid_plan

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
cp "$TMP/valid_approved.json" "$TMP/approved.json"
cp "$TMP/valid_plan.json" "$TMP/plan.json"
run_validator; expect_code "valid pinned set" 0 $?

# 11b. a plan that omits the security-critical repairs is stale, not approved
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
run_validator; expect_code "stale plan missing security repairs" 11 $?

echo "-- apply script: guard rails (no database contact) --"

# 12. missing SUPABASE_DB_URL -> nonzero from validator preflight OR guard
out=$(env -u SUPABASE_DB_URL PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_code "no SUPABASE_DB_URL" 2 $rc

# 13. with URL but no BACKUP_CONFIRMED -> exit 3
out=$(SUPABASE_DB_URL="postgresql://u:p@127.0.0.1:1/db" PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_code "no backup acknowledgement" 3 $rc
if printf '%s' "$out" | grep -q "postgresql://"; then bad "connection string leaked into output"; else ok "connection string not echoed"; fi

# 14. dry-run is read-only and exits 0
out=$(PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "dry run" 0 $rc
printf '%s' "$out" | grep -q "DRY RUN" && ok "dry run says nothing applied" || bad "dry run message missing"
[ -f supabase/convergence_apply_ledger.txt ] && bad "dry run wrote a ledger" || ok "dry run wrote no ledger"

# 14b. the apply path itself refuses a stale plan
out=$(SUPABASE_DB_URL="postgresql://u:p@127.0.0.1:1/db" BACKUP_CONFIRMED=1 PLAN_FILE="$PWD/supabase/contract/convergence_plan.json" APPROVED_FILE="$PWD/supabase/contract/convergence_plan.approved.json" bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "apply path refuses stale plan" 11 $rc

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

# 17. The generator must carry the forward security repairs even when the drift
#     reports justify nothing. They are invisible to it by construction, so this
#     is the property that stops a regenerated plan from silently dropping the
#     privilege/entitlement/audit closures. Real target, real drift, non-empty
#     derived set.
printf '%s' '{"target":"https://real.supabase.co","summary":{"drift":1},"drift":[{"kind":"function","name":"get_effective_business_entitlement","defined_in":"20260821170000_payment_entitlement_sync.sql"}]}' > "$TMP/placeholders/vr2.json"
CONV_VERIFY="$TMP/placeholders/vr2.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out2.json" python3 scripts/plan_migration_convergence.py >/dev/null 2>&1
expect_code "planner derives a non-empty plan from real drift" 0 $?
python3 - "$TMP/placeholders/out2.json" <<'PY' && ok "planner carries the forward security repairs" || bad "planner dropped the forward security repairs"
import json, sys
sys.path.insert(0, "scripts")
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS as repairs
plan = json.load(open(sys.argv[1]))
reviewed = set(plan["reviewed_apply_set"])
missing = [m for m in repairs if m not in reviewed]
if missing:
    print("missing repairs:", missing); raise SystemExit(1)
PY

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
