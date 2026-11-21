#!/usr/bin/env bash
# verify_rpc_guard_removal.sh — prove each guarded RPC's OWN authorization guard
# is load-bearing, by mutation.
#
# Why this exists: suite 46 asserts the cross-tenant EFFECT (the call is denied).
# For two RPCs a nested, also-guarded call raises first, so removing the RPC's
# own guard is NOT detected by suite 46 alone:
#     submit_timesheet      -> PERFORM recompute_timesheet_totals(...)
#     unlock_achievement    -> PERFORM award_xp(...)
# That is defense-in-depth, but it does not prove the RPC's own guard. This
# harness removes the RPC's own guard AND neutralizes the masking nested guard,
# then requires suite 46 to FAIL (exit 3). If it still passes, the RPC's own
# guard is decorative.
#
# Disposable copy of the migration only; the real file is restored on exit.
# Requires a disposable database with the migration chain applied (same DB the
# local CI battery uses) via PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE.
#
# Usage: bash scripts/verify_rpc_guard_removal.sh
set -u
cd "$(dirname "$0")/.."

MIG="supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"
SUITE="tests/database/46_resource_ownership_authorization.sql"
BAK=$(mktemp)
cp "$MIG" "$BAK"
trap 'cp "$BAK" "$MIG"; rm -f "$BAK"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }

psql_q() { psql -q -v ON_ERROR_STOP=1 "$@" >/dev/null 2>&1; }

# strip_guard <fn> <exact guard line(s)> : remove one exact substring from a body
strip() { # $1 = function name, $2 = literal text to delete
  python3 - "$MIG" "$1" "$2" <<'PY'
import re,sys
p,fn,needle=sys.argv[1],sys.argv[2],sys.argv[3]
s=open(p).read()
m=re.search(r"(create or replace function public\."+re.escape(fn)+r"\b.*?AS \$fn\$\n)(.*?)(\n\$fn\$;)",s,re.S|re.I)
assert m, f"function {fn} not found"
b=m.group(2)
assert needle in b, f"guard text not found in {fn}"
open(p,'w').write(s[:m.start(2)]+b.replace(needle,"",1)+s[m.end(2):])
PY
}

# guard_auth  : the business-ownership guard every business-scoped RPC carries
GA='  PERFORM public.assert_business_access(v_biz);'
# self guards (param bound to the caller)
SS='  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION '\''NOT_AUTHORIZED'\'' USING ERRCODE = '\''42501'\'';
  END IF;'
# the nested calls that mask an outer RPC's own guard
NEST_SUBMIT='  PERFORM public.recompute_timesheet_totals(p_timesheet_id);'
NEST_UNLOCK='    PERFORM public.award_xp(p_user_id, v_xp_reward, '\''achievement'\'', '\''Achievement unlocked'\'');'
# submit_timesheet's SECOND own guard (submitter must be in the business); it also
# masks the business-access guard, so both must go to prove the boundary.
SUB_SUBMITTER='  IF NOT EXISTS (SELECT 1 FROM public.staff s
                 WHERE s.id = p_submitter_id AND s.business_id = v_biz
                   AND s.user_id = auth.uid()) THEN
    RAISE EXCEPTION '\''NOT_AUTHORIZED'\'' USING ERRCODE = '\''42501'\'';
  END IF;'

# run_case <label> <rpc> <literal-to-strip> [<literal-to-strip> ...]
# Strips EVERY listed literal (the RPC's own guards AND any masking nested call),
# re-applies, and requires suite 46 to fail (exit 3). Passing here means the
# RPC's own authorization boundary is load-bearing.
run_case() {
  local label="$1" rpc="$2"; shift 2
  cp "$BAK" "$MIG"
  for lit in "$@"; do strip "$rpc" "$lit"; done
  if ! psql_q -f "$MIG"; then bad "$label: mutated migration failed to apply"; return; fi
  psql -q -v ON_ERROR_STOP=1 -f "$SUITE" >/dev/null 2>&1
  local rc=$?
  if [ "$rc" = "3" ]; then ok "$label: own guard removal detected (suite 46 exit 3)"; else bad "$label: own guard removal NOT detected (suite exit $rc)"; fi
}

echo "-- RPCs whose own guard is masked by a nested guarded call or a second guard --"
run_case "submit_timesheet"      submit_timesheet      "$GA" "$SUB_SUBMITTER" "$NEST_SUBMIT"
run_case "unlock_achievement"    unlock_achievement    "$SS" "$NEST_UNLOCK"

echo "-- control: a non-nested RPC must be detected on its own guard alone --"
run_case "deny_time_off"         deny_time_off         "$GA"

cp "$BAK" "$MIG"
psql_q -f "$MIG" || bad "pristine re-apply failed"
psql -q -v ON_ERROR_STOP=1 -f "$SUITE" >/dev/null 2>&1
[ "$?" = "0" ] && ok "pristine restored: suite 46 exit 0" || bad "pristine restored: suite 46 did not pass"

echo "guard-removal: passed $PASS | failed $FAIL"
[ "$FAIL" = "0" ]
