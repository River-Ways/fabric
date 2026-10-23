#!/usr/bin/env bash
# rehearse_convergence_from_live.sh -- production-equivalent convergence rehearsal
# built from the CURRENT live drift reports, not a hand-maintained list.
#
# WHY THIS EXISTS
# The earlier rehearsal (rehearse_convergence_upgrade.sh) recreates a FIXED,
# older drift shape. That drifts from reality: the live reports now name 15
# missing objects and 1 signature drift, and two of those objects
# (settle_verified_paystack_payment, settle_verified_paddle_subscription) are
# called by DEPLOYED edge functions. A rehearsal that models a stale drift
# cannot certify the plan that will actually be applied.
#
# This script derives every step from
#   supabase/contract/verification_report.json   (missing + drift)
#   supabase/contract/column_drift_report.json   (column drift)
# so the rehearsal moves with the reports.
#
# It proves three things the plan alone cannot:
#   1. the drift is recreated (a rehearsal that cannot fail proves nothing);
#   2. the reviewed set applies WITHOUT ABORTING on live's stale overloads and
#      renamed parameters -- the failure mode that only appears on an upgrade,
#      never on a fresh database;
#   3. every drifted item is recovered afterwards.
#
# Read-only with respect to production: it only ever writes to the local
# container named on the command line.
#
# Usage: bash scripts/rehearse_convergence_from_live.sh <container> <db>
set -uo pipefail
cd "$(dirname "$0")/.."

C="${1:?usage: rehearse_convergence_from_live.sh <container> <db>}"
DB="${2:-avenize}"
PSQL="psql -U postgres -d $DB -q -v ON_ERROR_STOP=1"

fail=0
note() { printf '  %s\n' "$*"; }
check() { if [ "$2" = "$3" ]; then printf '  ok   %s\n' "$1"; else printf '  FAIL %s (expected %s, got %s)\n' "$1" "$2" "$3"; fail=1; fi; }
sql()  { sudo -n docker exec "$C" sh -c "$PSQL -tAc \"$1\"" 2>/dev/null; }
runf() { sudo -n docker exec -i "$C" sh -c "$PSQL -f -" >/tmp/rh_run.log 2>&1; }
# Recreation is BEST-EFFORT and deliberately not ON_ERROR_STOP. It only has to
# approximate live. Some objects that live lacks cannot be dropped here because
# this rehearsal database is a full chain where dependents (policies) exist;
# `DROP FUNCTION can_export_business_data` aborts on exactly that. Halting there
# would leave the LATER hazards (the stale save_meeting_decision) un-recreated,
# which is what happened on the first run -- the assertion in step 2 caught it.
runf_lenient() { sudo -n docker exec -i "$C" sh -c "psql -U postgres -d $DB -q -f -" >/tmp/rh_run.log 2>&1; }

MISSING=supabase/contract/verification_report.json
COLS=supabase/contract/column_drift_report.json
# Rehearse the plan that will ACTUALLY be applied. Production applies
# `convergence_plan.approved.json` (sha256-pinned by approve_convergence_plan.py);
# reading the unreviewed `convergence_plan.json` here meant the rehearsal could pass
# on a set production would never run. Measured: removing a closure from the
# unreviewed file still PASSED, while the same removal from the approved file
# correctly FAILED.
PLAN=supabase/contract/convergence_plan.approved.json
for f in "$MISSING" "$COLS" "$PLAN"; do
  [ -f "$f" ] || { echo "FAIL: $f not found -- run verify-production.sh first"; exit 2; }
done

echo "== 1. recreate the CURRENT recorded production drift =="

# 1a. Drop exactly the objects the live report names as missing, plus the
# stale zero-arg demand_funnel overload that live carries (the report records
# demand_funnel as missing the CANONICAL signature; the zero-arg is the
# upgrade hazard, so the rehearsal must carry it).
python3 - "$MISSING" <<'PY' > /tmp/rh_drop.sql
import json, sys
d = json.load(open(sys.argv[1]))
print("-- generated from the live verification report")
for m in d.get("missing", []):
    n, k = m["name"], m["kind"]
    if k == "table":
        print(f"DROP TABLE IF EXISTS public.{n} CASCADE;")
    elif k == "bucket":
        # A bucket is a row in storage.buckets, not a relation or a function.
        # Without this branch the generator fell through to the function path and
        # emitted DROP FUNCTION for a bucket name, so the drift was never recreated
        # and the recovery assertion below could not be trusted.
        print(f"DELETE FROM storage.buckets WHERE id = '{n}';")
    else:
        # Drop by identity arguments so the exact overload goes, not the name.
        sig = m.get("signature") or m.get("identity_arguments")
        if sig:
            print(f"DROP FUNCTION IF EXISTS public.{n}({sig});")
        else:
            print(f"DO $d$ DECLARE r record; BEGIN FOR r IN SELECT p.oid::regprocedure AS s FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='{n}' LOOP EXECUTE 'DROP FUNCTION IF EXISTS '||r.s; END LOOP; END $d$;")
# Drift items are a DIFFERENT shape: the object is not absent, it is present under
# the wrong signature. The report records the drifted live parameter names but not
# their types, so drop every overload of that name and let the reviewed file
# recreate the canonical one. Without this the rehearsal leaves the stale
# signature in place and then falsely reports the drift as never recovered.
for m in d.get("drift", []):
    n = m["name"]
    print(f"DO $d$ DECLARE r record; BEGIN FOR r IN SELECT p.oid::regprocedure AS s FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='{n}' LOOP EXECUTE 'DROP FUNCTION IF EXISTS '||r.s; END LOOP; END $d$;")
PY
runf_lenient < /tmp/rh_drop.sql
note "dropped $(grep -c 'DROP' /tmp/rh_drop.sql) object statement(s) from the live report"

# 1b. Recreate the live stale zero-arg demand_funnel beside the canonical.
sudo -n docker exec "$C" sh -c "$PSQL -c \"CREATE OR REPLACE FUNCTION public.demand_funnel() RETURNS jsonb LANGUAGE sql AS \\\$x\\\$ SELECT '{}'::jsonb \\\$x\\\$\"" >/dev/null 2>&1
note "recreated the live stale zero-arg demand_funnel overload"

# 1c. Recreate the live record_financial_audit PARAMETER NAME (p_action), the
# shape that makes a bare CREATE OR REPLACE abort on upgrade.
#
# The stub must mirror live in the ways the closures assert on, or it manufactures
# failures that are artefacts of the rehearsal rather than of the plan:
#   * a NEW function is EXECUTE-granted to PUBLIC by default, so without the
#     REVOKE this stub is authenticated-callable and trips
#     zzzz..._tenant_rpc_authorization_closure's "SECURITY DEFINER + p_business_id
#     with no membership guard" assertion. Live's real sink denies anon (measured
#     42501) and the canonical one revokes PUBLIC/anon/authenticated.
#   * the body must reference auth.uid(), which is the same assertion's allowlist.
# Only the PARAMETER NAME is what this step exists to reproduce.
sudo -n docker exec "$C" sh -c "$PSQL -c \"DO \\\$d\\\$ BEGIN IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='record_financial_audit') THEN DROP FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb); END IF; END \\\$d\\\$\"" >/dev/null 2>&1
sudo -n docker exec "$C" sh -c "$PSQL -c \"CREATE FUNCTION public.record_financial_audit(p_business_id uuid, p_entity_type text, p_entity_id uuid, p_action text, p_before jsonb, p_after jsonb, p_metadata jsonb DEFAULT '{}'::jsonb) RETURNS uuid LANGUAGE sql SECURITY DEFINER AS \\\$x\\\$ SELECT p_entity_id WHERE auth.uid() IS NOT NULL \\\$x\\\$\"" >/dev/null 2>&1
sudo -n docker exec "$C" sh -c "$PSQL -c \"REVOKE ALL ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated\"" >/dev/null 2>&1
note "recreated the live record_financial_audit(p_action) parameter name"

# 1d. Drop the drifted columns the live column report names.
python3 - "$COLS" <<'PY' > /tmp/rh_cols.sql
import json, sys
d = json.load(open(sys.argv[1]))
seen = {}
for c in d.get("column_drift", []):
    seen.setdefault(c["table"], []).append(c["column"])
print("-- generated from the live column-drift report")
for t, cols in seen.items():
    parts = ", ".join(f"DROP COLUMN IF EXISTS {c}" for c in cols)
    print(f"ALTER TABLE public.{t} {parts};")
PY
runf_lenient < /tmp/rh_cols.sql
note "dropped the drifted columns across $(grep -c ALTER /tmp/rh_cols.sql) table(s)"

echo
echo "== 2. assert the drift exists (a rehearsal that cannot fail proves nothing) =="
check "stale zero-arg demand_funnel present" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='demand_funnel' and p.pronargs=0")"
check "record_financial_audit uses p_action"  "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and p.proargnames @> ARRAY['p_action']::text[]")"
check "save_meeting_decision 4-arg absent"    "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) like '%p_status%'")"
if [ "$fail" -ne 0 ]; then echo "DRIFT NOT RECREATED -- rehearsal is invalid"; exit 2; fi

echo
echo "== 3. apply ONLY the reviewed convergence set =="
SET=$(python3 -c "import json;print('\n'.join(json.load(open('$PLAN'))['reviewed_apply_set']))")
n=0
for m in $SET; do
  n=$((n+1))
  if sudo -n docker exec -i "$C" sh -c "$PSQL -f -" < "supabase/migrations/$m" >/tmp/rh_apply.log 2>&1; then
    printf '  ok   [%2d] %s\n' "$n" "$m"
  else
    printf '  FAIL [%2d] %s\n' "$n" "$m"; tail -4 /tmp/rh_apply.log; fail=1
  fi
done
echo "  applied $n migrations from the reviewed set"

echo
echo "== 4. assert every recorded drift item is recovered =="
python3 - "$MISSING" <<'PY' > /tmp/rh_assert.sh
import json, re, sys
d = json.load(open(sys.argv[1]))
# Canonical signatures live in the contract manifest: {name: "p_a uuid, p_b text"}.
# The drift report carries only names, and the live shape deliberately keeps a
# stale OVERLOAD for some names (demand_funnel), so a bare name count would read
# 2 and report a recovered item as failed. Assert the canonical signature exists.
manifest = json.load(open("supabase/contract/production_contract.json")).get("functions", {})

def type_list(args: str) -> str:
    """'p_business uuid, p_from timestamptz' -> 'uuid,timestamptz'"""
    out = []
    for part in args.split(","):
        part = part.strip()
        if not part:
            continue
        # drop the leading parameter name; keep the type (incl. multi-word types)
        out.append(re.sub(r"^\s*\S+\s+", "", part).strip())
    return ",".join(out)

print("# generated assertions")
for m in d.get("missing", []):
    n, k = m["name"], m["kind"]
    if k == "table":
        print(f'check "{n} present" "1" "$(sql "select count(*) from information_schema.tables where table_schema=\'public\' and table_name=\'{n}\'")"')
        continue
    if k == "bucket":
        # storage.buckets, not pg_proc. The missing-kind branch previously treated
        # a bucket as a function, so `files` was asserted with a pg_proc lookup and
        # reported absent even when the bucket existed.
        print(f'check "{n} present" "1" "$(sql "select count(*) from storage.buckets where id=\'{n}\'")"')
        continue
    args = manifest.get(n)
    # The manifest records overloads as a LIST of argument strings and single
    # signatures as a plain string. Handle both, or a genuinely multi-overload
    # name raises AttributeError instead of asserting.
    if isinstance(args, list):
        candidates = [a for a in args]
    elif isinstance(args, str):
        candidates = [args]
    else:
        candidates = []
    if candidates:
        # Compare CANONICAL types on both sides. The manifest writes short aliases
        # (timestamptz, int4) while pg_proc reports the canonical spelling
        # ("timestamp with time zone", "integer"), so a raw string compare fails on
        # every function that takes a timestamp or an integer. to_regtype resolves
        # both to the same canonical name -- verified: to_regtype('timestamptz') =
        # 'timestamp with time zone', to_regtype('int4') = 'integer'.
        def raw_types(a: str) -> list[str]:
            out = []
            for part in a.split(","):
                part = part.strip()
                if part:
                    out.append(re.sub(r"^\s*\S+\s+", "", part).strip())
            return out

        exprs = []
        for a in candidates:
            tl = raw_types(a)
            lit = ", ".join("'" + t.replace("'", "''") + "'" for t in tl)
            exprs.append(
                # COALESCE the two aggregates: a zero-argument function yields
                # array_agg over an empty set, which is NULL, so `NULL = NULL` is
                # NULL (not TRUE) and count(*) returned 0 — a correct apply was
                # reported as a failure. Coalescing both sides to an empty array
                # makes the zero-arg case compare equal, as it should.
                "(select COALESCE(array_agg((t::regtype)::text order by ord), '{}'::text[]) "
                "from unnest(p.proargtypes) with ordinality as u(t,ord)) "
                "= (select COALESCE(array_agg((x::regtype)::text order by ord), '{}'::text[]) "
                f"from unnest(array[{lit}]::text[]) with ordinality as u(x,ord))"
            )
        cond = " or ".join(exprs) if len(exprs) > 1 else exprs[0]
        # Expect EVERY recorded overload. Some names are legitimately overloaded
        # (can_export_scoped_data has a 1-arg and a 2-arg form), so a hardcoded
        # expectation of 1 reports a correct apply as a failure.
        expected = str(len(candidates))
        print(f'check "{n}({len(candidates)} recorded overload(s)) present" "{expected}" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname=\'public\' and p.proname=\'{n}\' and ({cond})")"')
        continue
    # No recorded arguments (e.g. a zero-arg function): a name count is exact.
    print(f'check "{n} present" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname=\'public\' and p.proname=\'{n}\'")"')
for c in json.load(open("supabase/contract/column_drift_report.json")).get("column_drift", []):
    print(f'check "{c["table"]}.{c["column"]} present" "1" "$(sql "select count(*) from information_schema.columns where table_schema=\'public\' and table_name=\'{c["table"]}\' and column_name=\'{c["column"]}\'")"')
PY
. /tmp/rh_assert.sh

echo
echo "== 5. upgrade hazards must be resolved, not merely survived =="
check "record_financial_audit now p_event_type" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and p.proargnames @> ARRAY['p_event_type']::text[]")"
check "record_financial_audit no p_action"      "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and p.proargnames @> ARRAY['p_action']::text[]")"
check "save_meeting_decision 4-arg present"     "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) like '%p_status%'")"

echo
if [ "$fail" -eq 0 ]; then
  echo "REHEARSAL PASS: current live drift recreated, reviewed set applied without abort, drift fully recovered."
  exit 0
else
  echo "REHEARSAL FAIL: see FAIL lines above."
  exit 1
fi
