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

# expect_refusal <label> <expected> <actual> <captured-output>
#
# A nonzero exit is not evidence of a deliberate refusal: an unhandled exception
# exits nonzero too, and a guard asserting only the code cannot tell them apart.
# Exactly that happened here — a report path outside ROOT made the planner crash
# with ValueError/exit 1, and the "refuses an empty derived plan" guard asserted
# exit 1, so it passed for years of runs while testing nothing. Any nonzero-exit
# guard must use this helper so a crash is reported as a failure.
expect_refusal() {
  if [ "$3" != "$2" ]; then bad "$1 (expected $2, got $3)"; return; fi
  if printf '%s' "$4" | grep -q "Traceback (most recent call last)"; then
    bad "$1 (exit $3 but CRASHED — traceback, not a refusal)"; return
  fi
  ok "$1 (exit $3, deliberate)"
}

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
# The committed snapshot may already carry some repairs (it is reviewed against a
# specific source state), so append only the ones it lacks. Appending blindly
# would duplicate an entry and make the fixture fail with exit 4, which is a
# validator rule about duplicates rather than anything this fixture is testing.
for m in repairs:
    if m not in approved["reviewed_apply_set"]:
        approved["reviewed_apply_set"].append(m)
    approved["migration_sha256"][m] = hashlib.sha256((root / m).read_bytes()).hexdigest()
json.dump(approved, open(approved_out, "w"))
json.dump({"reviewed_apply_set": approved["reviewed_apply_set"]}, open(plan_out, "w"))
PYEOF
}
build_valid_plan

# Build a genuinely stale plan: the valid one with a security-critical repair
# removed from both the plan and its snapshot. The fixtures below need a plan
# that is internally consistent but omits a repair, so the validator's refusal is
# specifically "missing security repairs" (exit 11) and not an approved-set
# mismatch. Previously these fixtures pointed at the committed plan and relied on
# it being stale; once the plan was regenerated to include the repairs they
# stopped exercising anything.
build_stale_plan() {
  python3 - "$TMP/valid_plan.json" "$TMP/valid_approved.json" \
             "$TMP/stale_plan.json" "$TMP/stale_approved.json" <<'PYEOF'
import json, sys

sys.path.insert(0, "scripts")
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS as repairs

plan_in, approved_in, plan_out, approved_out = sys.argv[1:5]
plan = json.load(open(plan_in))
approved = json.load(open(approved_in))

# Drop a repair that is actually present, from BOTH files, so the pair stays
# self-consistent and only the omission is under test.
victim = next((m for m in repairs if m in approved["reviewed_apply_set"]), None)
if victim is None:
    raise SystemExit("fixture error: the valid plan carries no security repair to remove")
for doc in (plan, approved):
    doc["reviewed_apply_set"] = [m for m in doc["reviewed_apply_set"] if m != victim]
approved["migration_sha256"].pop(victim, None)
json.dump(plan, open(plan_out, "w"))
json.dump(approved, open(approved_out, "w"))
print(f"stale fixture omits {victim}", file=sys.stderr)
PYEOF
}
build_stale_plan

VOUT=""
run_validator() { # uses $TMP overrides via env
  VOUT=$(REPO_ROOT="$PWD" PLAN_FILE="$TMP/plan.json" APPROVED_FILE="$TMP/approved.json" python3 "$TMP/validate.py" "$@" 2>&1)
}

# Same, but with the Supabase credentials removed from the environment.
#
# The "live proof unavailable" case must not depend on how the shell was
# invoked. The validator reads SUPABASE_URL/SUPABASE_KEY from the ambient
# environment, so on a workstation that has exported them (a live-probe session
# does) the probe runs for real, makes network calls, and the case either passes
# for the wrong reason or hangs past the test runner's timeout. Observed
# 2026-10-23: this harness passed 32/0 under a clean environment and timed out
# under one that had self-calibrated credentials from the deployed bundle.
run_validator_uncredentialed() {
  VOUT=$(REPO_ROOT="$PWD" PLAN_FILE="$TMP/plan.json" APPROVED_FILE="$TMP/approved.json" \
    env -u SUPABASE_URL -u SUPABASE_KEY -u SUPABASE_SERVICE_ROLE_KEY -u SUPABASE_DB_URL \
    python3 "$TMP/validate.py" "$@" 2>&1)
}

echo "-- validator: fail-closed modes --"

# 1. JSON parse failure
printf '{ this is not json' > "$TMP/plan.json"
run_validator; expect_refusal "unparseable plan" 2 $? "$VOUT"

# 2. missing reviewed_apply_set
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p.pop('reviewed_apply_set',None); p.pop('apply_set',None)
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "no reviewed_apply_set" 3 $? "$VOUT"

# 3. wrong type
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=42
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "reviewed_apply_set wrong type" 3 $? "$VOUT"

# 4. empty set without --verify-live
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "empty set without live proof" 10 $? "$VOUT"

# 5. empty set with --verify-live, but live probe cannot run (no creds)
run_validator_uncredentialed --verify-live
expect_refusal "empty set, live proof unavailable" 10 $? "$VOUT"

# 6. duplicates
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['a.sql','a.sql']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "duplicate entries" 4 $? "$VOUT"

# 7. not a .sql basename
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['../etc/passwd']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "path traversal entry" 9 $? "$VOUT"

# 8. differs from approved snapshot
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=['20200101000000_evil.sql']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "unapproved entry" 5 $? "$VOUT"

# 9. approved snapshot missing
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
rm -f "$TMP/approved.json"
run_validator; expect_refusal "approved snapshot missing" 6 $? "$VOUT"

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
run_validator; expect_refusal "migration hash changed after review" 8 $? "$VOUT"

# 11. happy path
cp "$TMP/valid_approved.json" "$TMP/approved.json"
cp "$TMP/valid_plan.json" "$TMP/plan.json"
run_validator; expect_code "valid pinned set" 0 $?

# 11b. a plan that omits the security-critical repairs is stale, not approved
cp "$TMP/stale_plan.json" "$TMP/plan.json"
cp "$TMP/stale_approved.json" "$TMP/approved.json"
run_validator; expect_refusal "stale plan missing security repairs" 11 $? "$VOUT"

echo "-- apply script: guard rails (no database contact) --"

# 12. missing SUPABASE_DB_URL -> nonzero from validator preflight OR guard
out=$(env -u SUPABASE_DB_URL PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_refusal "no SUPABASE_DB_URL" 2 $rc "$out"

# 13. with URL but no BACKUP_CONFIRMED -> exit 3
out=$(SUPABASE_DB_URL="postgresql://u:p@127.0.0.1:1/db" PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh 2>&1); rc=$?
expect_refusal "no backup acknowledgement" 3 $rc "$out"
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
out=$(PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "dry run" 0 $rc
printf '%s' "$out" | grep -q "DRY RUN" && ok "dry run says nothing applied" || bad "dry run message missing"
after=$(ledger_state)
[ "$before" = "$after" ] && ok "dry run left the ledger untouched ($after)" || bad "dry run modified the ledger ($before -> $after)"

# 14b. the apply path itself refuses a stale plan
out=$(SUPABASE_DB_URL="postgresql://u:p@127.0.0.1:1/db" BACKUP_CONFIRMED=1 PLAN_FILE="$TMP/stale_plan.json" APPROVED_FILE="$TMP/stale_approved.json" bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_refusal "apply path refuses stale plan" 11 $rc "$out"

echo "-- planner: refuses to overwrite a reviewed plan from placeholder/empty input --"

# 15. placeholder reports -> exit 2, plan untouched
mkdir -p "$TMP/placeholders"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$TMP/placeholders/vr.json"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$TMP/placeholders/cd.json"
printf '%s' '{"reviewed_apply_set":["SENTINEL.sql"]}' > "$TMP/placeholders/out.json"
cp "$TMP/placeholders/out.json" "$TMP/placeholders/out.before"
POUT=$(CONV_VERIFY="$TMP/placeholders/vr.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out.json" python3 scripts/plan_migration_convergence.py 2>&1); prc=$?
expect_refusal "planner refuses placeholder reports" 2 $prc "$POUT"
diff -q "$TMP/placeholders/out.before" "$TMP/placeholders/out.json" >/dev/null 2>&1 \
  && ok "placeholder refusal left the plan untouched" || bad "placeholder refusal overwrote the plan"

# 16. real target but empty drift -> exit 1, plan untouched
printf '%s' '{"target":"https://real.supabase.co","summary":{"missing":0},"missing_objects":[]}' > "$TMP/placeholders/vr.json"
printf '%s' '{"target":"https://real.supabase.co","summary":{"drift":0},"column_drift":[]}' > "$TMP/placeholders/cd.json"
POUT=$(CONV_VERIFY="$TMP/placeholders/vr.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out.json" python3 scripts/plan_migration_convergence.py 2>&1); prc=$?
expect_refusal "planner refuses an empty derived plan" 1 $prc "$POUT"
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
# The closure rule must stay function-scoped. A drifted TABLE name must never
# enter closure_targets: `business_branding` appears in two unrelated closure
# files, and matching it by name would pull in migrations that restore nothing.
#
# Asserted on the artifact rather than on two filenames, because whether those
# files are selected legitimately changes as production changes. What must not
# change is that every closure target is a function.
plan = json.loads(Path("supabase/contract/convergence_plan.json").read_text())
contract = json.loads(Path("supabase/contract/production_contract.json").read_text())
tables = {o["name"] for o in contract["objects"] if o["kind"] == "table"}
targets = set(plan["summary"]["closure_targets"])
leaked = sorted(targets & tables)
if leaked:
    print("closure_targets contains table name(s):", leaked)
sys.exit(1 if leaked else 0)
PY
expect_code "closure rule does not over-reach on drifted table names" 0 $?

echo "-- order-dependency preflight: ALTER-before-CREATE must fail closed --"

# A closure that ALTERs a column created later in the same set aborts the apply
# partway through (42703). The checker must catch that and must not simply flag
# every ALTER it sees.
python3 - >"$TMP/unsafe_plan.json" <<'PY'
import json
print(json.dumps({"reviewed_apply_set": [
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql",
    "20261008200500_shadowed_column_repair.sql",
]}))
PY
out=$(python3 scripts/check_convergence_order_dependencies.py --plan "$TMP/unsafe_plan.json" 2>&1); rc=$?
expect_refusal "order checker refuses ALTER before its CREATE" 1 $rc "$out"
printf '%s' "$out" | grep -q "business_entitlements.feature" \
  && ok "order checker names the offending column" || bad "order checker did not name the column"

# Same two files, correct order -> must pass. Without this the guard would be
# satisfied by a checker that fails everything.
python3 - >"$TMP/safe_plan.json" <<'PY'
import json
print(json.dumps({"reviewed_apply_set": [
    "20261008200500_shadowed_column_repair.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql",
]}))
PY
out=$(python3 scripts/check_convergence_order_dependencies.py --plan "$TMP/safe_plan.json" 2>&1); rc=$?
expect_code "order checker accepts the corrected order" 0 $rc

# -- SQL-language body reading a table the set creates LATER must fail closed --
# A SQL body is parsed at CREATE, so a forward reference aborts the apply. This
# is the shape that hid the missing security_audit_log: zzzc_my_security_events
# reads the table in a LANGUAGE sql body.
python3 - >"$TMP/sqlbody_plan.json" <<'PY'
import json
print(json.dumps({"reviewed_apply_set": [
    "zzzc_my_security_events.sql",
    "zzzb_security_audit_log_bootstrap.sql",
]}))
PY
out=$(python3 scripts/check_convergence_order_dependencies.py --plan "$TMP/sqlbody_plan.json" 2>&1); rc=$?
expect_code "order checker refuses a SQL body reading a later-created table" 1 $rc
case "$out" in
  *security_audit_log*) ok "order checker names the forward-referenced table" ;;
  *) bad "order checker did not name security_audit_log" ;;
esac

# Corrected order -> must pass.
python3 - >"$TMP/sqlbody_safe.json" <<'PY'
import json
print(json.dumps({"reviewed_apply_set": [
    "zzzb_security_audit_log_bootstrap.sql",
    "zzzc_my_security_events.sql",
]}))
PY
out=$(python3 scripts/check_convergence_order_dependencies.py --plan "$TMP/sqlbody_safe.json" 2>&1); rc=$?
expect_code "order checker accepts the SQL body after its table" 0 $rc

# The whole chain must stay clean, and the fix must be in the approved set.
out=$(python3 scripts/check_convergence_order_dependencies.py --all 2>&1); rc=$?
expect_code "full migration chain has no forward SQL-body reference" 0 $rc
python3 - <<'PY' >"$TMP/hasfix"
import json
s = json.load(open("supabase/contract/convergence_plan.approved.json"))["reviewed_apply_set"]
print("yes" if "zzzb_security_audit_log_bootstrap.sql" in s else "no")
PY
case "$(cat "$TMP/hasfix")" in
  yes) ok "approved set creates security_audit_log before its readers" ;;
  *) bad "approved set omits zzzb_security_audit_log_bootstrap.sql" ;;
esac

# The reviewed set and the whole chain must both be clean.
out=$(python3 scripts/check_convergence_order_dependencies.py 2>&1); rc=$?
expect_code "approved apply set has no unsafe ordering" 0 $rc

out=$(python3 scripts/check_convergence_order_dependencies.py --all 2>&1); rc=$?
expect_code "full migration chain has no unsafe ordering" 0 $rc


# A migration applied with --single-transaction must not contain transaction
# control. An in-file COMMIT ends the wrapping transaction, so a statement after
# it survives a later failure — measured: 1 row present after the error with the
# inner COMMIT, 0 without. This is the mechanism by which the tenant-RPC closure
# would leave `assert_business_access` redefined to a helper that does not exist,
# reached by 128 callers.
out=$(python3 scripts/check_apply_atomicity.py 2>&1); rc=$?
expect_code "approved apply set is safe to apply atomically" 0 $rc

# Negative control: the checker must actually detect transaction control, or the
# guard above is asserting that a no-op returns zero.
mkdir -p "$TMP/atom"
# The hazard is a *failable statement after* the in-file COMMIT — that statement
# runs outside the wrapping transaction and survives a later failure. A trailing
# COMMIT with nothing after it is only advisory, so the fixture must put a
# statement after it or the control asserts nothing.
printf 'BEGIN;\ncreate table t(x int);\nCOMMIT;\ninsert into t values (1);\n' > "$TMP/atom/bad.sql"
out=$(python3 -c "
import sys; sys.path.insert(0, 'scripts')
from pathlib import Path
from check_apply_atomicity import scan
print([f for f in scan(Path('$TMP/atom/bad.sql')) if f[1] == 'blocking'])
" 2>&1)
case "$out" in
  *statement-after-commit*) ok "atomicity checker detects a statement after an in-file COMMIT" ;;
  *) bad "atomicity checker missed in-file transaction control: $out" ;;
esac

# And it must NOT flag a plpgsql END; inside a dollar-quoted body, or the check
# reports 30-odd false positives on the chain and gets ignored.
cat > "$TMP/atom/ok.sql" <<'SQLEOF'
CREATE FUNCTION f() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  RETURN;
END;
$$;
SQLEOF
out=$(python3 -c "
import sys; sys.path.insert(0, 'scripts')
from pathlib import Path
from check_apply_atomicity import scan
print(scan(Path('$TMP/atom/ok.sql')))
" 2>&1)
case "$out" in
  "[]") ok "atomicity checker ignores plpgsql END inside a body" ;;
  *) bad "atomicity checker false-positives on a plpgsql body: $out" ;;
esac

echo
echo "-- reviewed-set coverage check: must inspect the APPROVED set (issue #618) --"
# The full input-integrity suite runs here so it actually EXECUTES in CI.
# No workflow runs tests/*.py today — check_test_discovery.py cross-checks only
# vitest paths — so a Python suite is discovered but never run. Invoking it from
# this script, which the convergence-plan-guards job does run, closes that.
if python3 -m unittest tests.test_coverage_checker_input_integrity \
     > "$TMP/suite.out" 2>&1; then
  ok "coverage checker input-integrity suite ($(sed -n 's/^Ran \([0-9]*\) tests.*/\1/p' "$TMP/suite.out") tests)"
else
  bad "coverage checker input-integrity suite failed"
  tail -6 "$TMP/suite.out" | sed 's/^/      /'
fi
# The check is blocking (supabase.reviewed_set.table_coverage) and governance
# invokes it with no --plan, so its default decides which set is validated. It
# defaulted to the UNAPPROVED plan while production applies the approved one; a
# divergence meant the gate could validate one set while production applied
# another and still report PASS. Mirrored tree with DELIBERATELY divergent plans.
mkdir -p "$TMP/cov/scripts" "$TMP/cov/supabase/contract"
cp scripts/check_reviewed_set_table_coverage.py "$TMP/cov/scripts/"
ln -s "$PWD/supabase/migrations" "$TMP/cov/supabase/migrations"
python3 - "$TMP/cov" <<'PYEOF'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
approved = json.loads(Path("supabase/contract/convergence_plan.approved.json").read_text())
divergent = json.loads(json.dumps(approved))
boot = "zzzb_security_audit_log_bootstrap.sql"
assert boot in approved["reviewed_apply_set"], "fixture premise: bootstrap is approved"
divergent["reviewed_apply_set"] = [f for f in divergent["reviewed_apply_set"] if f != boot]
(root / "supabase/contract/convergence_plan.approved.json").write_text(json.dumps(approved))
(root / "supabase/contract/convergence_plan.json").write_text(json.dumps(divergent))
PYEOF

out=$(python3 "$TMP/cov/scripts/check_reviewed_set_table_coverage.py" 2>&1); rc=$?
if [ "$rc" = "0" ] && printf '%s' "$out" | grep -q "30 migrations"; then
  ok "coverage check reads the APPROVED set when plans diverge (exit 0, 30 migrations)"
else
  bad "coverage check read the wrong set: expected the approved 30 (exit 0), got exit $rc: $out"
fi

# The check itself must still work: pointed at the divergent set it must report
# the unresolved read. A fix that blunts the check would pass the case above.
out=$(python3 "$TMP/cov/scripts/check_reviewed_set_table_coverage.py" \
        --plan "$TMP/cov/supabase/contract/convergence_plan.json" 2>&1); rc=$?
if [ "$rc" = "1" ] && printf '%s' "$out" | grep -q "security_audit_log"; then
  ok "coverage check still reports the unresolved read on the divergent set (exit 1)"
else
  bad "coverage check no longer detects the defect: exit $rc: $out"
fi

# Fail-closed inputs. "Nothing to check" is not "everything passed": an empty set
# cannot be distinguished from a plan that failed to build.
echo '{"reviewed_apply_set": []}' > "$TMP/cov/empty.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/empty.json" 2>&1); rc=$?
expect_refusal "coverage check refuses an EMPTY set (was exit 0/OK)" 2 "$rc" "$out"

out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/nope.json" 2>&1); rc=$?
expect_refusal "coverage check refuses a MISSING plan file" 2 "$rc" "$out"

printf '{not json' > "$TMP/cov/bad.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/bad.json" 2>&1); rc=$?
expect_refusal "coverage check refuses MALFORMED JSON" 2 "$rc" "$out"

echo '{"summary": {}}' > "$TMP/cov/nokey.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/nokey.json" 2>&1); rc=$?
expect_refusal "coverage check refuses a plan with NO reviewed_apply_set (was KeyError)" 2 "$rc" "$out"

# The set must be the one AUTHORISED for the candidate, not merely some JSON that
# exists: EVERY migration must be bound to reviewed content. An absent pin used to
# be skipped, so a migration could be added to the set without review and still
# pass. validate_convergence_plan.py already refuses this (exit 8); the coverage
# check now agrees.
python3 - "$TMP/cov/nopin.json" <<'PYEOF'
import json, sys
from pathlib import Path
d = json.loads(Path("supabase/contract/convergence_plan.approved.json").read_text())
d["migration_sha256"].pop(d["reviewed_apply_set"][0])
Path(sys.argv[1]).write_text(json.dumps(d))
PYEOF
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/nopin.json" 2>&1); rc=$?
if [ "$rc" = "3" ] && printf '%s' "$out" | grep -q "no sha256 pin"; then
  ok "coverage check refuses an UNPINNED migration (was skipped, exit 0/OK)"
else
  bad "coverage check skipped an unpinned migration: exit $rc: $out"
fi

# A pin that is not 64 lowercase hex cannot bind content. Uses a REAL migration
# filename so the malformed-pin rule is what fires, not the absent-file rule.
python3 - "$TMP/cov/badpin.json" <<'PYEOF'
import json, sys
from pathlib import Path
d = json.loads(Path("supabase/contract/convergence_plan.approved.json").read_text())
first = d["reviewed_apply_set"][0]
d["reviewed_apply_set"] = [first]
d["migration_sha256"] = {first: "not-a-hash"}
Path(sys.argv[1]).write_text(json.dumps(d))
PYEOF
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/badpin.json" 2>&1); rc=$?
if [ "$rc" = "3" ] && printf '%s' "$out" | grep -q "malformed sha256 pin"; then
  ok "coverage check refuses a MALFORMED sha256 pin (exit 3)"
else
  bad "coverage check accepted a malformed pin: exit $rc: $out"
fi

echo '{"reviewed_apply_set": ["a.sql"]}' > "$TMP/cov/nopinmap.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/nopinmap.json" 2>&1); rc=$?
expect_refusal "coverage check refuses a plan with NO migration_sha256 map" 2 "$rc" "$out"

# An entry is a bare FILENAME, never a path. Accepting a path let the check be
# pointed at a file outside supabase/migrations and parse it as though it were a
# migration. Mirrors validate_convergence_plan.py exit 9.
echo '{"reviewed_apply_set": ["../../../../etc/passwd.sql"], "migration_sha256": {}}' > "$TMP/cov/trav.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/trav.json" 2>&1); rc=$?
if [ "$rc" = "2" ] && printf '%s' "$out" | grep -q "bare migration filenames"; then
  ok "coverage check refuses a PATH TRAVERSAL entry as bad input (exit 2)"
else
  bad "coverage check accepted a traversal entry: exit $rc: $out"
fi

echo '{"reviewed_apply_set": ["sub/dir.sql"], "migration_sha256": {}}' > "$TMP/cov/sep.json"
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/sep.json" 2>&1); rc=$?
if [ "$rc" = "2" ] && printf '%s' "$out" | grep -q "bare migration filenames"; then
  ok "coverage check refuses a path-separator entry as bad input (exit 2)"
else
  bad "coverage check accepted a separator entry: exit $rc: $out"
fi

# A migration whose CONTENT changed after review is not the set that was reviewed.
python3 - "$TMP/cov/drifted.json" <<'PYEOF'
import json, sys
from pathlib import Path
d = json.loads(Path("supabase/contract/convergence_plan.approved.json").read_text())
d["migration_sha256"][d["reviewed_apply_set"][0]] = "0" * 64
Path(sys.argv[1]).write_text(json.dumps(d))
PYEOF
out=$(python3 scripts/check_reviewed_set_table_coverage.py --plan "$TMP/cov/drifted.json" 2>&1); rc=$?
if [ "$rc" = "3" ] && printf '%s' "$out" | grep -q "sha256 differs"; then
  ok "coverage check refuses a set whose files drifted from their approved pins (exit 3)"
else
  bad "coverage check accepted sha256 drift: exit $rc: $out"
fi

out=$(python3 scripts/check_reviewed_set_table_coverage.py 2>&1); rc=$?
if [ "$rc" = "0" ] && printf '%s' "$out" | grep -q "OK"; then
  ok "coverage check passes on the real approved set (exit 0)"
else
  bad "coverage check failed on the real approved set: exit $rc: $out"
fi

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
