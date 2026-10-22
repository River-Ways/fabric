-- Fix: invoice reconciliation aborted because its audit sink was never defined.
--
-- THE DEFECT
-- public.reconcile_invoice_payment(uuid) performs, as its final step:
--
--   perform public.record_financial_audit(
--     v.business_id, 'invoice', v.id, 'payment_reconciled',
--     null, to_jsonb(v), jsonb_build_object(...));
--
-- No migration ever created public.record_financial_audit.
--
-- MEASURED (fresh chain):
--   select public.reconcile_invoice_payment(...)
--     -> ERROR 42883 function public.record_financial_audit(uuid, unknown, uuid,
--        unknown, unknown, jsonb, jsonb) does not exist
--
-- The whole RPC therefore aborted, so the invoice status, amount_paid, balance
-- and the payments reconciliation columns were never written. A received
-- payment could not be reconciled against its invoice.
--
-- WHY THIS WAS NOT ALREADY OBVIOUS
-- 20260914172247_security_harden_financial_audit_sink_v1.sql already noticed the
-- function was missing, but it only guarded its own REVOKE with
-- `EXCEPTION WHEN undefined_function THEN NULL`. That stopped the security file
-- from aborting; it did not create the function, so the CALL SITE stayed broken.
-- A missing object guarded at one reference is still missing at every other.
--
-- WHY DEFINED HERE RATHER THAN REMOVING THE CALL
-- The call is correct: a reconciliation that changes financial state must leave
-- an audit trail, and the reconcile path is a money path. Deleting the audit
-- call to make the test pass would remove exactly the evidence the product
-- needs. Defining the sink restores the intended behaviour.
--
-- It writes to public.avenize_audit_events - the canonical finance audit sink
-- already used by public.avenize_create_audit_event - rather than inventing a
-- second audit table.
--
-- Actor identity is taken from auth.uid() inside the function, never from a
-- caller-supplied parameter, so a caller cannot attribute an audit event to
-- someone else.
--
-- SECURITY: SECURITY DEFINER with a pinned search_path, because the sink table
-- is RLS-scoped and the reconcile path must be able to write it. EXECUTE is
-- revoked from client roles - this is an internal sink, not a client RPC. The
-- REVOKE is repeated in the zzzz_ role-authorization closure, which sorts after
-- the blanket grant in 998 and is the only place a REVOKE survives it.
--
-- Idempotent: DROP-then-CREATE, not bare CREATE OR REPLACE.
--
-- CREATE OR REPLACE cannot rename a parameter: PostgreSQL resolves the function
-- by its IDENTITY ARGUMENTS (types), finds the existing one, and then refuses
-- because a parameter name changed:
--
--   ERROR: cannot change name of input parameter "p_action"
--   HINT:  Use DROP FUNCTION record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) first.
--
-- MEASURED live (kgsgqvatyleetyquffya): the deployed function is
--   record_financial_audit(p_business_id, p_entity_type, p_entity_id,
--                          p_action, p_before, p_after, p_metadata)
-- — identical types, `p_action` where this file says `p_event_type`. So a bare
-- CREATE OR REPLACE ABORTS the forward apply of the whole chain at this file,
-- and the live function keeps the old name, which is why the contract probe
-- reports it as signature drift rather than missing.
--
-- The DROP is guarded: it fires only when the existing function's parameter
-- names differ from the canonical ones, so an already-correct database is
-- untouched and a re-apply is a no-op. ACLs are re-applied unconditionally
-- below, so the drop cannot leave the sink over-permissive.
DO $migrate$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname = 'record_financial_audit'
       AND oidvectortypes(p.proargtypes)
           = 'uuid, text, uuid, text, jsonb, jsonb, jsonb'
       AND p.proargnames IS DISTINCT FROM
           ARRAY['p_business_id','p_entity_type','p_entity_id',
                 'p_event_type','p_before','p_after','p_metadata']::text[]
  ) THEN
    DROP FUNCTION public.record_financial_audit(uuid, text, uuid, text, jsonb, jsonb, jsonb);
  END IF;
END $migrate$;

CREATE OR REPLACE FUNCTION public.record_financial_audit(
  p_business_id uuid,
  p_entity_type text,
  p_entity_id uuid,
  p_event_type text,
  p_before jsonb,
  p_after jsonb,
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_id uuid;
BEGIN
  INSERT INTO public.avenize_audit_events (
    business_id, entity_type, entity_id, action, event_type,
    before_data, after_data, actor_id, actor_user_id, metadata
  ) VALUES (
    p_business_id, p_entity_type, p_entity_id, p_event_type, p_event_type,
    p_before, p_after, auth.uid(), auth.uid(), COALESCE(p_metadata, '{}'::jsonb)
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_financial_audit(uuid, text, uuid, text, jsonb, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid, text, uuid, text, jsonb, jsonb, jsonb)
  TO service_role;

-- Assert the reconcile path can now complete its audit step. Calls the sink
-- directly with the same shape the reconcile RPC uses.
DO $verify$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
  v_id uuid;
  v_seen int;
BEGIN
  IF to_regclass('public.avenize_audit_events') IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.organizations(id, name) VALUES (v_org, 'financial-audit-probe');
  INSERT INTO public.businesses(id, name, organization_id) VALUES (v_biz, 'financial-audit-probe', v_org);

  v_id := public.record_financial_audit(
    v_biz, 'invoice', gen_random_uuid(), 'payment_reconciled',
    NULL, '{"total":100}'::jsonb, '{"paid_amount":100}'::jsonb);

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'record_financial_audit returned no id';
  END IF;

  SELECT count(*) INTO v_seen
    FROM public.avenize_audit_events
   WHERE id = v_id AND business_id = v_biz AND action = 'payment_reconciled';

  IF v_seen <> 1 THEN
    RAISE EXCEPTION 'financial audit event was not written to the sink';
  END IF;

  DELETE FROM public.avenize_audit_events WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
END $verify$;
