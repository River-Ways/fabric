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

# shellcheck source=scripts/lib/hermetic_env.sh
. scripts/lib/hermetic_env.sh

# Hermetic by construction. `validate_convergence_plan.py --verify-live` shells
# out to probe_convergence_state.py, which resolves its URL as SUPABASE_URL *or*
# VITE_SUPABASE_URL. Neutralizing every spelling is defensive hardening rather
# than a proven leak fix here: that probe reads its KEY only from SUPABASE_KEY /
# SUPABASE_SERVICE_ROLE_KEY (not VITE_SUPABASE_ANON_KEY), so a VITE_-only
# environment already fails closed on the missing key. The scrub is still worth
# doing — it is the same shape that DID leak in test_verifier_negatives.sh, and
# it costs nothing to keep both suites consistent.
neutralize_supabase_env
if ! assert_hermetic; then
  echo "convergence guard suite aborted: environment is not hermetic" >&2
  exit 1
fi

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }
# expect_code <label> <expected> <actual>
expect_code() { if [ "$3" = "$2" ]; then ok "$1 (exit $3)"; else bad "$1 (expected $2, got $3)"; if [ -n "${out:-}" ]; then printf "%s\\n" "$out" >&2; fi; fi; }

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
# This is an isolated test fixture, not an approval artifact. Re-pin every
# migration in the fixture to the current branch bytes so each negative control
# reaches the guard it is intended to exercise rather than failing early on an
# unrelated stale hash from the committed approval snapshot.
for m in approved["reviewed_apply_set"]:
    path = root / m
    if not path.is_file():
        raise SystemExit(f"fixture error: required migration is missing: {m}")
    approved["migration_sha256"][m] = hashlib.sha256(path.read_bytes()).hexdigest()
if isinstance(approved.get("summary"), dict):
    approved["summary"]["reviewed_apply_migrations"] = len(approved["reviewed_apply_set"])
json.dump(approved, open(approved_out, "w"))
json.dump({
    "reviewed_apply_set": approved["reviewed_apply_set"],
    "summary": {"reviewed_apply_migrations": len(approved["reviewed_apply_set"])},
}, open(plan_out, "w"))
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
    # Keep the displayed count consistent with the list. The exit-12 invariant
    # (CL-52) is checked BEFORE the exit-11 "missing security repairs" rule, so a
    # fixture that drops an entry without adjusting the summary trips the count
    # rule first and never exercises the omission it is built to test.
    if isinstance(doc.get("summary"), dict):
        doc["summary"]["reviewed_apply_migrations"] = len(doc["reviewed_apply_set"])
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
    "${SCRUB[@]}" -u SUPABASE_DB_URL \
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
#
# Re-copy the real plan first: test 7 left the temp plan holding a single
# traversal entry, so mutating it in place would test against a 1-entry set
# rather than the reviewed one.
#
# Keep the SAME count and swap one entry for an unapproved one. The exit-12
# count invariant (CL-52) is checked before the exit-5 approved-set diff and
# compares BOTH documents' summaries against the plan's set length, so a
# different-length fixture would trip the count rule and never reach the diff
# rule this case exists to exercise. An equal-length swap isolates the diff.
cp "$TMP/valid_plan.json" "$TMP/plan.json"
cp "$TMP/valid_approved.json" "$TMP/approved.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1]))
s=list(p['reviewed_apply_set'])
s[0]='20200101000000_evil.sql'
p['reviewed_apply_set']=s
if isinstance(p.get('summary'), dict):
    p['summary']['reviewed_apply_migrations'] = len(s)
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_refusal "unapproved entry" 5 $? "$VOUT"

# 9. approved snapshot missing
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
rm -f "$TMP/approved.json"
run_validator; expect_refusal "approved snapshot missing" 6 $? "$VOUT"

# 10. sha256 changed after review (restore plan + approved, corrupt a migration hash)
cp "$TMP/valid_plan.json" "$TMP/plan.json"
cp "$TMP/valid_approved.json" "$TMP/approved.json"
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
python3 - "$TMP/valid_approved.json" <<'PY' >"$TMP/hasfix"
import json, sys
s = json.load(open(sys.argv[1]))["reviewed_apply_set"]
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
out=$(python3 scripts/check_apply_atomicity.py --plan "$TMP/valid_plan.json" 2>&1); rc=$?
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

# Strict production-equivalent authorization must survive all convergence edits.
# Both positive and adversarial fixtures run without live credentials.
out=$(python3 tests/test_strict_tenant_rpc_closure.py 2>&1); rc=$?
expect_code "strict tenant authorization and 8 SQL RPC revokes" 0 "$rc"
# The live database has an authenticated-only log_security_event writer.
# A storage bootstrap alone cannot restore pre-auth failed-login events.
out=$(python3 tests/test_auth_audit_convergence_guard.py 2>&1); rc=$?
expect_code "secure anonymous audit writer closure" 0 "$rc"
if [ "$rc" -ne 0 ]; then printf '%s\n' "$out"; fi

# -- final-state authorization (Task 7) -------------------------------------
# The tenant closure asserts its invariant at ITS OWN position. A migration that
# runs later and grants EXECUTE moves the database past the assertion without
# re-checking it (measured: function_privilege_closure sits at position 28 of
# the reviewed set, after the closure at 24). This evaluates the same invariant
# against the final state, and carries its own negative control (it re-runs the
# evaluation with one membership predicate removed and must report an offender).
out=$(APPROVED_FILE="$TMP/valid_approved.json" python3 scripts/check_final_authorization_state.py 2>&1); rc=$?
expect_code "final-state authorization: no later grant reopens a guarded RPC" 0 "$rc"
[ "$rc" -eq 0 ] || printf '%s\n' "$out"
case "$out" in
  *"negative control"*|*"self-test: predicate removal detected"*)
    ok "final-state authorization check carries a discriminating negative control" ;;
  *) bad "final-state authorization check did not report its self-test: $out" ;;
esac

# -- frontend contract repair (Task 6) -------------------------------------
# 90 of the 93 frontend column references are declared in the chain but were
# never applied (CREATE TABLE IF NOT EXISTS no-op). The repair must be derived
# from those declarations, not hand-written, or it drifts the way the
# hand-maintained SECURITY_REPAIR_MIGRATIONS list did.
out=$(python3 scripts/generate_frontend_contract_repair.py --check 2>&1); rc=$?
expect_code "frontend contract repair is reproducible from the chain" 0 "$rc"
[ "$rc" -eq 0 ] || printf '%s\n' "$out"

# Coverage: every measured gap is either repaired here or an allowlisted owner
# decision. A gap that is neither must fail the run, not disappear silently.
out=$(python3 scripts/generate_frontend_contract_repair.py --report 2>&1); rc=$?
expect_code "frontend gap report builds without refusing" 0 "$rc"
case "$out" in
  *'"gaps_total": 93'*'"repaired": 90'*'"undeclared_excluded": ['*)
    ok "every frontend gap is repaired or an allowlisted owner decision (90+3=93)" ;;
  *) bad "frontend gap coverage drifted: $out" ;;
esac

# The repair must be IN the reviewed apply set — a repair that exists but is not
# applied is exactly the CL-58 defect shape.
out=$(PLAN_FILE="$TMP/valid_plan.json" APPROVED_FILE="$TMP/valid_approved.json" python3 -c "
import json, os
plan = json.load(open(os.environ['PLAN_FILE']))
appr = json.load(open(os.environ['APPROVED_FILE']))
assert '20261025000000_frontend_contract_column_repair.sql' in plan['reviewed_apply_set']
assert '20261025000000_frontend_contract_column_repair.sql' in appr['reviewed_apply_set']
print('in-set')
" 2>&1); rc=$?
expect_code "frontend contract repair is registered in plan and approved set" 0 "$rc"

# Negative control: an undeclared gap that is NOT in the allowlist must be
# refused. Without this, the generator could drop any gap and still exit 0.
mkdir -p "$TMP/fgaps"
printf '{"no_such_table.no_such_column": {"write": ["src/probe.tsx"]}}' > "$TMP/fgaps/gaps.json"
FRONTEND_GAPS="$TMP/fgaps/gaps.json" FRONTEND_REPAIR_OUT="$TMP/fgaps/repair.sql" \
  FRONTEND_REPAIR_REPORT="$TMP/fgaps/report.json" \
  python3 scripts/generate_frontend_contract_repair.py --report >/dev/null 2>"$TMP/fgaps/err.txt"
rc=$?
if [ "$rc" -ne 0 ] && grep -q "no_such_table.no_such_column" "$TMP/fgaps/err.txt"; then
  ok "generator refuses an undeclared gap that is not an allowlisted decision"
else
  bad "generator accepted an undeclared gap (rc=$rc): $(cat "$TMP/fgaps/err.txt")"
fi

# And a hand-edited repair must fail --check: the committed file has to equal a
# fresh derivation from the chain.
# Extend the fixture with a gap that IS declared in the chain, derive the
# migration from it, then hand-edit the result: --check must reject it.
python3 - "$TMP/fgaps" <<'PYEOF' > /dev/null 2>&1 || true
import json, pathlib, sys
p = pathlib.Path(sys.argv[1]) / 'gaps.json'
d = json.loads(p.read_text()); d['comments.entity_id'] = {'write': ['src/CommentsAndTimeline.tsx']}
p.write_text(json.dumps(d))
PYEOF
FRONTEND_GAPS="$TMP/fgaps/gaps.json" FRONTEND_REPAIR_OUT="$TMP/fgaps/handwritten.sql" \
  FRONTEND_REPAIR_REPORT="$TMP/fgaps/report.json" \
  python3 scripts/generate_frontend_contract_repair.py >/dev/null 2>&1
printf 'ALTER TABLE public.x ADD COLUMN IF NOT EXISTS hand_edit TEXT;
' >> "$TMP/fgaps/handwritten.sql"
FRONTEND_GAPS="$TMP/fgaps/gaps.json" FRONTEND_REPAIR_OUT="$TMP/fgaps/handwritten.sql" \
  python3 scripts/generate_frontend_contract_repair.py --check >/dev/null 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then
  ok "--check rejects a hand-edited repair migration"
else
  bad "--check accepted a hand-edited repair migration"
fi

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
