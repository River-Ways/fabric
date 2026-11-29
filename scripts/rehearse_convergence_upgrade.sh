#!/usr/bin/env bash
# rehearse_convergence_upgrade.sh -- production-equivalent UPGRADE rehearsal.
#
# Fresh-database success is not production upgrade safety. This script builds a
# database that already carries the recorded production drift, then applies ONLY
# the reviewed convergence set, and asserts the drift is fully recovered.
#
# The drift is recreated from the committed convergence plan, not invented:
#   - 6 tables missing the exact columns the plan records
#   - 8 objects (7 functions + 1 table) absent
#   - 1 signature drift (stale 3-arg save_meeting_decision)
#
# Usage: bash scripts/rehearse_convergence_upgrade.sh <container-name>
# Exit 0 = drift recreated, reviewed set applied, drift fully recovered.
set -uo pipefail
cd "$(dirname "$0")/.."

C="${1:?usage: rehearse_convergence_upgrade.sh <container>}"
PSQL="psql -U postgres -d avenize -q -v ON_ERROR_STOP=1"

fail=0
note() { printf '  %s\n' "$*"; }
check() { # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then printf '  ok   %s\n' "$1"; else printf '  FAIL %s (expected %s, got %s)\n' "$1" "$2" "$3"; fail=1; fi
}
sql() { sudo -n docker exec "$C" sh -c "$PSQL -tAc \"$1\""; }

echo "== 1. recreate the recorded production drift =="

# 1a. drop the 16 drifted columns (6 tables) -- the plan's exact list.
sudo -n docker exec -i "$C" sh -c "$PSQL -f -" <<'SQL' >/dev/null 2>&1
ALTER TABLE public.activity_timeline  DROP COLUMN IF EXISTS entity_type;
ALTER TABLE public.comments           DROP COLUMN IF EXISTS entity_type;
ALTER TABLE public.business_branding  DROP COLUMN IF EXISTS address,
                                      DROP COLUMN IF EXISTS custom_name,
                                      DROP COLUMN IF EXISTS custom_tagline,
                                      DROP COLUMN IF EXISTS email,
                                      DROP COLUMN IF EXISTS phone,
                                      DROP COLUMN IF EXISTS website;
ALTER TABLE public.cost_centers       DROP COLUMN IF EXISTS code,
                                      DROP COLUMN IF EXISTS name;
ALTER TABLE public.demand_activity    DROP COLUMN IF EXISTS action,
                                      DROP COLUMN IF EXISTS details,
                                      DROP COLUMN IF EXISTS entity_id,
                                      DROP COLUMN IF EXISTS entity_type,
                                      DROP COLUMN IF EXISTS lead_id;
ALTER TABLE public.meeting_captures   DROP COLUMN IF EXISTS deleted_at;
SQL
echo "  dropped 16 columns across 6 tables"

# 1b. recreate the recorded production EXPORT state. Dropping the objects alone
# is not enough: production also carries the pre-closure 038 policies, which are
# permissive (user_id only) and do not consult export authority. Without this the
# rehearsal cannot detect that the reviewed set restores the table gate but not
# the dependent storage.objects policy -- the CL-21 defect this step exists for.
sudo -n docker exec -i "$C" sh -c "$PSQL -f -" <<'SQL' >/dev/null 2>&1
DROP POLICY IF EXISTS data_exports_storage_read_current_authority ON storage.objects;
DROP POLICY IF EXISTS "Users can read own data exports" ON storage.objects;
CREATE POLICY "Users can read own data exports" ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id='data-exports' and (storage.foldername(name))[1]=(select auth.uid())::text);
DROP POLICY IF EXISTS data_exports_insert ON public.data_exports;
DROP POLICY IF EXISTS data_exports_update ON public.data_exports;
CREATE POLICY data_exports_insert ON public.data_exports FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());
CREATE POLICY data_exports_update ON public.data_exports FOR UPDATE TO authenticated
  USING (user_id = auth.uid());
DROP FUNCTION IF EXISTS public.can_export_scoped_data(uuid, text);
SQL
echo "  recreated the permissive pre-closure export state"

# 1c. drop exactly the 8 objects the plan records as MISSING_OBJECT.
# Deliberately NOT `CASCADE` and deliberately not a superset: the earlier draft
# dropped can_export_scoped_data/export_authority_for_user too, and CASCADE
# removed the dependent storage.objects export policy -- which production HAS.
# That manufactured a failure the reviewed set was not responsible for.
sudo -n docker exec -i "$C" sh -c "$PSQL -f -" <<'SQL' >/dev/null 2>&1
DROP TABLE IF EXISTS public.comment_attachments;
DROP FUNCTION IF EXISTS public.can_export_business_data(uuid);
DROP FUNCTION IF EXISTS public.demand_funnel(uuid);
DROP FUNCTION IF EXISTS public.my_security_events(integer);
DROP FUNCTION IF EXISTS public.reconcile_email_campaign(uuid);
DROP FUNCTION IF EXISTS public.record_announcement_view(uuid);
DROP FUNCTION IF EXISTS public.record_business_capture(uuid, jsonb, text);
DROP FUNCTION IF EXISTS public.staff_hr_sensitive(uuid);
SQL
echo "  dropped the 8 recorded missing objects"

# 1d. recreate the signature drift: a stale 3-arg save_meeting_decision.
sudo -n docker exec -i "$C" sh -c "$PSQL -f -" <<'SQL' >/dev/null 2>&1
DROP FUNCTION IF EXISTS public.save_meeting_decision(uuid, text, text, text);
CREATE FUNCTION public.save_meeting_decision(p_meeting_id uuid, p_decision_text text, p_rationale text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $fn$ SELECT NULL::void $fn$;
SQL
echo "  recreated the stale 3-arg save_meeting_decision"

# 1e. recreate the second live signature drift: record_financial_audit names its
# fourth parameter `p_action`, while the canonical contract says `p_event_type`.
# This matters because CREATE OR REPLACE *cannot* rename an input parameter --
# PostgreSQL raises 42P13 "cannot change name of input parameter" and the whole
# migration aborts. The repair therefore depends on the guarded DROP in
# zzzz..._financial_audit_sink_definition.sql. Without modelling the drift here
# that branch is never exercised and the rehearsal cannot prove the repair.
sudo -n docker exec -i "$C" sh -c "$PSQL -f -" <<'SQL' >/dev/null 2>&1
DROP FUNCTION IF EXISTS public.record_financial_audit(uuid, text, uuid, text, jsonb, jsonb, jsonb);
CREATE FUNCTION public.record_financial_audit(
  p_business_id uuid, p_entity_type text, p_entity_id uuid,
  p_action text, p_before jsonb, p_after jsonb,
  p_metadata jsonb DEFAULT '{}'::jsonb
) RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $fn$
  SELECT gen_random_uuid() $fn$;
-- Match production's intended grant posture. 20260914172247 revokes this
-- internal sink from client roles and grants it to service_role only; in this
-- rehearsal it runs BEFORE the function exists, so its guarded REVOKE is a
-- no-op and the default PUBLIC grant would otherwise survive. Leaving the
-- default grant makes the fixture MORE permissive than production and trips the
-- tenant closure's "still accepts p_business_id without a membership guard"
-- assertion, which then rolls the whole closure back under --single-transaction.
REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
  TO service_role;
SQL
echo "  recreated the drifted record_financial_audit(p_action)"

echo
echo "== 2. assert the drift exists (a rehearsal that cannot fail proves nothing) =="
check "activity_timeline.entity_type absent" "0" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='activity_timeline' and column_name='entity_type'")"
check "business_branding.website absent"    "0" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='business_branding' and column_name='website'")"
check "demand_activity.lead_id absent"      "0" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='demand_activity' and column_name='lead_id'")"
check "comment_attachments absent"          "0" "$(sql "select count(*) from information_schema.tables where table_schema='public' and table_name='comment_attachments'")"
check "can_export_business_data absent"     "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='can_export_business_data'")"
check "save_meeting_decision 4-arg absent"  "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) like '%p_status%'")"
check "save_meeting_decision 3-arg present" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) not like '%p_status%'")"
check "record_financial_audit drift present (p_action)" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and pg_get_function_arguments(p.oid) like '%p_action%'")"
check "storage export policy absent"        "0" "$(sql "select count(*) from pg_policies where schemaname='storage' and policyname='data_exports_storage_read_current_authority'")"
check "data_exports INSERT policy permissive" "1" "$(sql "select count(*) from pg_policies where schemaname='public' and tablename='data_exports' and cmd='INSERT' and with_check not like '%can_export%'")"
if [ "$fail" -ne 0 ]; then echo "DRIFT NOT RECREATED -- rehearsal is invalid"; exit 2; fi

echo
echo "== 3. apply ONLY the reviewed convergence set =="
# Source of truth: the DERIVED plan. The approved file is an override for a
# deliberate operator freeze; falling back to it silently would mean testing a
# stale set against fresh drift.
PLAN="${CONV_PLAN:-supabase/contract/convergence_plan.json}"
[ -f "$PLAN" ] || { echo "FAIL: plan $PLAN not found"; exit 2; }
SET=$(python3 -c "
import json;print('\n'.join(json.load(open('$PLAN'))['reviewed_apply_set']))")
echo "  plan: $PLAN"
n=0
for m in $SET; do
  n=$((n+1))
  if sudo -n docker exec "$C" sh -c "$PSQL -f /tmp/migrations/$m" >/tmp/reh_apply.log 2>&1; then
    printf '  ok   [%2d] %s\n' "$n" "$m"
  else
    printf '  FAIL [%2d] %s\n' "$n" "$m"; tail -5 /tmp/reh_apply.log; fail=1
  fi
done
echo "  applied $n migrations from the reviewed set"

echo
echo "== 4. assert the drift is fully recovered =="
check "activity_timeline.entity_type present" "1" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='activity_timeline' and column_name='entity_type'")"
check "comments.entity_type present"          "1" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='comments' and column_name='entity_type'")"
check "business_branding 6 cols present"      "6" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='business_branding' and column_name in ('address','custom_name','custom_tagline','email','phone','website')")"
check "cost_centers code+name present"        "2" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='cost_centers' and column_name in ('code','name')")"
check "demand_activity 5 cols present"        "5" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='demand_activity' and column_name in ('action','details','entity_id','entity_type','lead_id')")"
check "meeting_captures.deleted_at present"   "1" "$(sql "select count(*) from information_schema.columns where table_schema='public' and table_name='meeting_captures' and column_name='deleted_at'")"
check "comment_attachments present"           "1" "$(sql "select count(*) from information_schema.tables where table_schema='public' and table_name='comment_attachments'")"
check "can_export_business_data present"      "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='can_export_business_data'")"
check "can_export_scoped_data(2-arg) present" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='can_export_scoped_data' and pg_get_function_identity_arguments(p.oid) like '%,%'")"
check "demand_funnel present"                 "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='demand_funnel'")"
check "my_security_events present"            "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='my_security_events'")"
check "reconcile_email_campaign present"      "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='reconcile_email_campaign'")"
check "record_announcement_view present"      "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_announcement_view'")"
check "record_business_capture present"       "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_business_capture'")"
check "staff_hr_sensitive present"            "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='staff_hr_sensitive'")"
check "save_meeting_decision 4-arg present"   "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) like '%p_status%'")"
check "no ambiguous 3-arg overload remains"   "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='save_meeting_decision' and pg_get_function_identity_arguments(p.oid) not like '%p_status%'")"
# The rename repair: exactly one overload, carrying the canonical parameter name.
check "record_financial_audit renamed to p_event_type" "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and pg_get_function_arguments(p.oid) like '%p_event_type%'")"
check "record_financial_audit single overload"         "1" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit'")"
check "record_financial_audit p_action fully gone"     "0" "$(sql "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_financial_audit' and pg_get_function_arguments(p.oid) like '%p_action%'")"

echo
echo "== 5. export authorization must be installed AND enforce denials =="
check "data_exports INSERT policy present"    "1" "$(sql "select count(*) from pg_policies where schemaname='public' and tablename='data_exports' and cmd='INSERT'")"
check "owner trigger present"                 "1" "$(sql "select count(*) from pg_trigger where tgrelid='public.data_exports'::regclass and tgname='data_exports_default_owner'")"
check "INSERT policy consults both RPCs"      "1" "$(sql "select count(*) from pg_policies where schemaname='public' and tablename='data_exports' and cmd='INSERT' and with_check like '%can_export_scoped_data%' and with_check like '%can_export_business_data%'")"
# The storage.objects half of CL-21. The reviewed set restores the data_exports
# table gate but NOT this policy unless the storage-closure file is included --
# this is the assertion that was missing and let the defect through.
check "storage export policy present"         "1" "$(sql "select count(*) from pg_policies where schemaname='storage' and policyname='data_exports_storage_read_current_authority'")"
check "storage policy binds export authority" "1" "$(sql "select count(*) from pg_policies where schemaname='storage' and policyname='data_exports_storage_read_current_authority' and qual like '%can_export_business_data%' and qual like '%can_export_scoped_data%' and qual like '%completed%'")"
check "no broad storage export bypass"        "0" "$(sql "select count(*) from pg_policies where schemaname='storage' and tablename='objects' and cmd='SELECT' and policyname <> 'data_exports_storage_read_current_authority' and qual ilike '%data-exports%'")"

echo
if [ "$fail" -eq 0 ]; then echo "REHEARSAL PASS: production-equivalent drift fully recovered by the reviewed set."; exit 0
else echo "REHEARSAL FAIL: see FAIL lines above."; exit 1; fi
