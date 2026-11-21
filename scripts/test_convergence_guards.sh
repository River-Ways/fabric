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

# 4. empty set is REFUSED because the required security migrations are absent.
#    This is the same defect the fix targets, reached through the empty-set
#    branch: before the fix an empty set with live proof exited 0 and the
#    closures would never be applied.
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "empty set missing required migrations" 11 $?

# 5. empty set with --verify-live still refused for the same reason (the
#    required-set check precedes the empty-set branch)
run_validator --verify-live; expect_code "empty set + live proof still refused" 11 $?

# 6. duplicates (required migrations kept present so this exercises exit 4,
#    not the required-set gate which is checked first)
REQ1=zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql
REQ2=zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql
python3 - "$TMP/plan.json" "$REQ1" "$REQ2" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[sys.argv[2],sys.argv[2],sys.argv[3]]
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "duplicate entries" 4 $?

# 7. not a .sql basename (required migrations kept present -> exit 9)
python3 - "$TMP/plan.json" "$REQ1" "$REQ2" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[sys.argv[2],sys.argv[3],'../etc/passwd']
json.dump(p,open(sys.argv[1],'w'))
PY
run_validator; expect_code "path traversal entry" 9 $?

# 8. differs from approved snapshot (required set still present -> pure
#    equality failure, so this exercises exit 5 rather than the required-set
#    gate which would otherwise fire first)
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
python3 - "$TMP/plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1]))
p['reviewed_apply_set']=list(p['reviewed_apply_set'])+['20200101000000_evil.sql']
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

echo "-- required security migrations (drift-invisible closures) --"

# 11a. the plan DROPS a required security migration -> exit 11
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
python3 - "$TMP/plan.json" "$TMP/approved.json" <<'PY'
import json,sys
req="zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
p=json.load(open(sys.argv[1])); p['reviewed_apply_set']=[m for m in p['reviewed_apply_set'] if m!=req]
json.dump(p,open(sys.argv[1],'w'))
a=json.load(open(sys.argv[2])); a['reviewed_apply_set']=[m for m in a['reviewed_apply_set'] if m!=req]
a['migration_sha256'].pop(req,None)
json.dump(a,open(sys.argv[2],'w'))
PY
run_validator; expect_code "required migration dropped from the plan" 11 $?

# 11b. plan keeps it, but the APPROVED SNAPSHOT drops it -> exit 12
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
python3 - "$TMP/approved.json" <<'PY'
import json,sys
req="zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
a=json.load(open(sys.argv[1])); a['reviewed_apply_set']=[m for m in a['reviewed_apply_set'] if m!=req]
a['migration_sha256'].pop(req,None)
json.dump(a,open(sys.argv[1],'w'))
PY
run_validator; expect_code "required migration dropped from the approved snapshot" 12 $?

# 11c. control: both present -> exit 0
cp supabase/contract/convergence_plan.json "$TMP/plan.json"
cp supabase/contract/convergence_plan.approved.json "$TMP/approved.json"
run_validator; expect_code "required migrations present" 0 $?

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

echo "-- closure verifier: a guard that is not executable code must not count --"

# 17. The verifier must not be satisfiable by a guard that exists only in prose.
#     Each mutation removes the REAL guard from one function body and leaves a
#     non-executable mention behind; the verifier must exit 1 every time.
# Work on a throwaway copy: the real migration is never mutated, so an
# interrupted run cannot leave a stripped guard in the repository.
M2_REAL="supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
M2="$TMP/m2.sql"
cp "$M2_REAL" "$M2"
cp "$M2" "$TMP/m2.bak"
strip_variant() { # $1 = python replacement for the real guard call
  python3 - "$M2" "$1" <<'PY'
import re,sys
p,repl=sys.argv[1],sys.argv[2]
s=open(p).read()
m=re.search(r"(create or replace function public\.get_account_balance.*?AS \$fn\$\n)(.*?)(\n\$fn\$;)", s, re.S|re.I)
b=re.sub(r"PERFORM public\.assert_business_access\(v_biz\);", repl, m.group(2), count=1)
open(p,'w').write(s[:m.start(2)]+b+s[m.end(2):])
PY
}
for spec in \
  "block-comment|/* assert_business_access(v_biz); */" \
  "string-literal|RAISE NOTICE 'assert_business_access(v_biz) would go here';" \
  "dollar-quoted-literal|RAISE NOTICE \$msg\$ assert_business_access(v_biz); \$msg\$;" \
  "identifier-substring|v_assert_business_access_flag := true;" \
  "line-comment|-- assert_business_access(v_biz);" \
  "nested-block-comment|/* outer /* inner */ PERFORM public.assert_business_access(v_biz); */" \
  "e-string-desync|RAISE NOTICE E'\\''; RAISE NOTICE ' assert_business_access(v_biz); ';" \
  "anon-only-authuid|IF auth.uid() IS NULL THEN RAISE EXCEPTION 'no session'; END IF;" \
  "self-compare-decoy|IF auth.uid() = auth.uid() THEN RAISE EXCEPTION 'no session'; END IF;" \
  "local-assign-decoy|v_noop := auth.uid();" \
; do
  name="${spec%%|*}"; repl="${spec#*|}"
  cp "$TMP/m2.bak" "$M2"
  strip_variant "$repl"
  REDTEAM_CLOSURE_FILE="$M2" python3 scripts/verify_redteam_closure.py >/dev/null 2>&1
  expect_code "closure verifier rejects $name guard" 1 $?
done

# Omitting a whole re-declared RPC must fail: the live insecure definition would
# otherwise remain in place while the file still applies.
cp "$TMP/m2.bak" "$M2"
python3 - "$M2" <<'PY'
import re,sys
p=sys.argv[1]
open(p,'w').write(re.sub(r"create or replace function public\.get_full_team.*?\$fn\$;", "", open(p).read(), count=1, flags=re.S|re.I))
PY
REDTEAM_CLOSURE_FILE="$M2" python3 scripts/verify_redteam_closure.py >/dev/null 2>&1
expect_code "closure verifier rejects an omitted RPC" 1 $?

# A second definition of a guarded RPC must fail: the later CREATE OR REPLACE
# would override the guarded body.
cp "$TMP/m2.bak" "$M2"
printf '\nCREATE OR REPLACE FUNCTION public.get_account_balance(p_id uuid) RETURNS jsonb LANGUAGE sql SECURITY DEFINER AS $fn$ SELECT '"'"'{}'"'"'::jsonb; $fn$;\n' >>"$M2"
REDTEAM_CLOSURE_FILE="$M2" python3 scripts/verify_redteam_closure.py >/dev/null 2>&1
expect_code "closure verifier rejects a duplicate redefinition" 1 $?

cp "$TMP/m2.bak" "$M2"
REDTEAM_CLOSURE_FILE="$M2" python3 scripts/verify_redteam_closure.py >/dev/null 2>&1
expect_code "closure verifier accepts the real guards (control)" 0 $?

echo
echo "guards passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
