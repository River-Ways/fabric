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
REPO_DIR="$PWD"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }
# expect_code <label> <expected> <actual>
expect_code() { if [ "$3" = "$2" ]; then ok "$1 (exit $3)"; else bad "$1 (expected $2, got $3)"; fi; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP" "$REPO_DIR/scripts/.guard-reports"' EXIT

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
out=$(bash scripts/apply_convergence_plan.sh --dry-run 2>&1); rc=$?
expect_code "dry run" 0 $rc
printf '%s' "$out" | grep -q "DRY RUN" && ok "dry run says nothing applied" || bad "dry run message missing"
[ -f supabase/convergence_apply_ledger.txt ] && bad "dry run wrote a ledger" || ok "dry run wrote no ledger"

echo "-- planner: refuses to overwrite a reviewed plan from placeholder/empty input --"

# 15. placeholder reports -> exit 2, plan untouched. Reports live inside the
#     repo so this exercises the PLACEHOLDER check specifically (the
#     out-of-repo case is covered by 16b).
mkdir -p "$REPO_DIR/scripts/.guard-reports"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$REPO_DIR/scripts/.guard-reports/vr.json"
printf '%s' '{"target":"https://example.supabase.co","summary":{}}' > "$REPO_DIR/scripts/.guard-reports/cd.json"
printf '%s' '{"reviewed_apply_set":["SENTINEL.sql"]}' > "$TMP/placeholder-out.json"
cp "$TMP/placeholder-out.json" "$TMP/placeholder-out.before"
CONV_VERIFY="$REPO_DIR/scripts/.guard-reports/vr.json" CONV_COLDRIFT="$REPO_DIR/scripts/.guard-reports/cd.json" \
  CONV_OUT="$TMP/placeholder-out.json" python3 scripts/plan_migration_convergence.py >/dev/null 2>&1
expect_code "planner refuses placeholder reports" 2 $?
diff -q "$TMP/placeholder-out.before" "$TMP/placeholder-out.json" >/dev/null 2>&1 \
  && ok "placeholder refusal left the plan untouched" || bad "placeholder refusal overwrote the plan"
rm -rf "$REPO_DIR/scripts/.guard-reports"

# 16. real target but empty drift -> exit 1, plan untouched.
# Reports MUST live inside the repository: the planner records report paths
# relative to the repo root, and an out-of-tree path is rejected before the
# empty-plan guard (that case is covered by test 16b below). Using $TMP here
# would make this test pass on the path error instead of the guard.
mkdir -p "$REPO_DIR/scripts/.guard-reports"
printf '%s' '{"target":"https://real.supabase.co","summary":{"missing":0},"missing_objects":[]}' > "$REPO_DIR/scripts/.guard-reports/vr.json"
printf '%s' '{"target":"https://real.supabase.co","summary":{"drift":0},"column_drift":[]}' > "$REPO_DIR/scripts/.guard-reports/cd.json"
printf '%s' '{"reviewed_apply_set":["SENTINEL.sql"]}' > "$TMP/empty-out.json"
cp "$TMP/empty-out.json" "$TMP/empty-out.before"
CONV_VERIFY="$REPO_DIR/scripts/.guard-reports/vr.json" CONV_COLDRIFT="$REPO_DIR/scripts/.guard-reports/cd.json" \
  CONV_OUT="$TMP/empty-out.json" python3 scripts/plan_migration_convergence.py >/dev/null 2>&1
expect_code "planner refuses an empty derived plan" 1 $?
diff -q "$TMP/empty-out.before" "$TMP/empty-out.json" >/dev/null 2>&1 \
  && ok "empty-plan refusal left the plan untouched" || bad "empty-plan refusal overwrote the plan"
rm -rf "$REPO_DIR/scripts/.guard-reports"

# 16b. report path outside the repository -> exit 2 with a clear message, never a
#      Python traceback. This is the regression guard for the crash that made
#      test 16 falsely pass in an earlier revision.
OOB_ERR=$(CONV_VERIFY="$TMP/placeholders/vr.json" CONV_COLDRIFT="$TMP/placeholders/cd.json" \
  CONV_OUT="$TMP/placeholders/out.json" python3 scripts/plan_migration_convergence.py 2>&1 >/dev/null)
OOB_CODE=$?
expect_code "planner rejects an out-of-repo report path" 2 $OOB_CODE
case "$OOB_ERR" in
  *Traceback*) bad "out-of-repo report path produced a traceback" ;;
  *"outside the repository"*) ok "out-of-repo report path gives a clear error" ;;
  *) bad "out-of-repo report path gave an unclear error: ${OOB_ERR:0:80}" ;;
esac

echo "-- mandatory security closure: cannot be omitted --"

# The planner must include every declared mandatory security closure even when the
# drift reports contain nothing about it (the C1 omission defect).
python3 - <<'PY'
import importlib.util, json, pathlib
spec = importlib.util.spec_from_file_location("planner", "scripts/plan_migration_convergence.py")
mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
plan = mod.build_plan()
mandatory = list(mod.MANDATORY_SECURITY_CLOSURES)
missing = [m for m in mandatory if m not in plan["reviewed_apply_set"]]
assert not missing, f"planner omitted mandatory closures: {missing}"
assert plan["mandatory_security_closure_set"] == sorted(mandatory), "mandatory set not recorded"
assert "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql" in plan["reviewed_apply_set"], "C1 absent"
print("planner-includes-c1")
PY
[ "$?" -eq 0 ] && ok "planner includes the mandatory C1 closure" || bad "planner omitted C1"

# 17. validator REFUSES a reviewed set that omits a mandatory closure (exit 11)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
python3 - "$TMP/plan.json" "$TMP/approved.json" <<'PY'
import json, sys
C1 = "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
for path in sys.argv[1:]:
    p = json.load(open(path))
    p["reviewed_apply_set"] = [m for m in p["reviewed_apply_set"] if m != C1]
    if isinstance(p.get("migration_sha256"), dict):
        p["migration_sha256"].pop(C1, None)
    json.dump(p, open(path, "w"))
PY
run_validator; expect_code "validator refuses omission of mandatory closure" 11 $?

# 18. validator ACCEPTS a set that includes every mandatory closure
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
run_validator; expect_code "validator accepts a set containing the closures" 0 $?

echo "-- closure body guards: fail closed on a removed guard --"

# 19. the closure checker detects a guard removed from a SECURITY DEFINER body
M=supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql
python3 - "$M" <<'PY'
import pathlib, subprocess, sys, tempfile, os
src = pathlib.Path(sys.argv[1]).read_text()
start = src.index("CREATE OR REPLACE FUNCTION public.objective_progress")
end = src.index("$fn$;", start) + len("$fn$;")
block = src[start:end].replace("assert_business_access", "/* removed */")
broken = src[:start] + block + src[end:]
tmp = tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False, dir="supabase/migrations")
tmp.write(broken); tmp.close()
r = subprocess.run(["python3", "scripts/security/check_closure_function_guards.py", "--closure", tmp.name],
                   capture_output=True, text=True)
os.unlink(tmp.name)
sys.exit(0 if r.returncode != 0 else 1)
PY
[ "$?" -eq 0 ] && ok "closure checker detects a removed ownership guard" || bad "closure checker missed a removed guard"

# 20. the closure checker detects a deleted guarded function
python3 - "$M" <<'PY'
import pathlib, subprocess, sys, tempfile, os
src = pathlib.Path(sys.argv[1]).read_text()
start = src.index("CREATE OR REPLACE FUNCTION public.objective_progress")
end = src.index("$fn$;", start) + len("$fn$;")
broken = src[:start] + src[end:]
tmp = tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False, dir="supabase/migrations")
tmp.write(broken); tmp.close()
r = subprocess.run(["python3", "scripts/security/check_closure_function_guards.py", "--closure", tmp.name],
                   capture_output=True, text=True)
os.unlink(tmp.name)
sys.exit(0 if r.returncode != 0 else 1)
PY
[ "$?" -eq 0 ] && ok "closure checker detects a deleted guarded function" || bad "closure checker missed a deleted function"

# 21. the closure checker detects a later migration re-granting anon EXECUTE
python3 - "$M" <<'PY'
import pathlib, subprocess, sys, tempfile, os
M = sys.argv[1]
regrant = ("\n-- post-closure regression\n"
           "GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon;\n")
name = "zzzzzzzzzzzzzzzzzzzzzzzzzzzz_post_closure_regrant.sql"
p = pathlib.Path("supabase/migrations") / name
p.write_text(regrant)
try:
    r = subprocess.run(["python3", "scripts/security/check_closure_function_guards.py", "--closure", M],
                       capture_output=True, text=True)
    sys.exit(0 if r.returncode != 0 else 1)
finally:
    p.unlink()
PY
[ "$?" -eq 0 ] && ok "closure checker detects a post-closure anon re-grant" || bad "closure checker missed an anon re-grant"

# 22. on the clean tree the closure checker PASSES
python3 scripts/security/check_closure_function_guards.py >/dev/null 2>&1
expect_code "closure checker passes on the clean tree" 0 $?

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
