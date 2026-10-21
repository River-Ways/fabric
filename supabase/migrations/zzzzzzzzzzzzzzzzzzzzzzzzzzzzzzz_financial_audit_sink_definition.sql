-- Define the financial audit sink that two earlier migrations already assume
-- exists, and stop avenize_create_audit_event from violating its own table.
--
-- 20260914172247_security_harden_financial_audit_sink_v1.sql already writes
--
--   REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
--     FROM PUBLIC, anon, authenticated;
--   GRANT  EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
--     TO service_role;
--
-- and its own comment records that no migration defines the function, so those
-- statements are skipped by an undefined_function handler. 20261021002500
-- (reconcile_invoice_payment) then calls it as
--
--   record_financial_audit(v.business_id,'invoice',v.id,'payment_reconciled',null,
--                          to_jsonb(v), jsonb_build_object(...))
--
-- so invoice reconciliation currently raises 42883 on a fresh chain. This defines
-- the function with the exact signature those migrations name, writing to the
-- canonical avenize_audit_events sink, and applies the intended lockdown.
--
-- Separately, avenize_create_audit_event inserts into avenize_audit_events
-- without event_type, which is NOT NULL (20261008200500 added the column), so
-- that RPC could never succeed either. It has no callers today, but it is a
-- registered "critical" contract object, so the NOT NULL is satisfied here.

-- ---------- the audit sink the payment path depends on ----------
CREATE OR REPLACE FUNCTION public.record_financial_audit(
  p_business_id UUID,
  p_entity_type TEXT,
  p_entity_id UUID,
  p_action TEXT,
  p_extra JSONB,
  p_before JSONB,
  p_after JSONB
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_id UUID;
BEGIN
  INSERT INTO public.avenize_audit_events (
    business_id, entity_type, entity_id, action, event_type,
    before_data, after_data, metadata, actor_id
  ) VALUES (
    p_business_id, p_entity_type, p_entity_id, p_action,
    p_entity_type || '.' || p_action,
    p_before, p_after, COALESCE(p_extra, '{}'::jsonb), auth.uid()
  )
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;

-- The lockdown 20260914172247 intended, now that the function actually exists.
REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)
  TO service_role;

-- ---------- satisfy the NOT NULL avenize_create_audit_event ignores ----------
-- Body, parameter defaults, security model and grants are preserved from
-- 20260909235950_thick_core_transaction_integrity.sql verbatim; the only change
-- is the event_type value required by the NOT NULL added in 20261008200500.
CREATE OR REPLACE FUNCTION public.avenize_create_audit_event(
  p_business_id uuid,p_entity_type text,p_entity_id uuid,p_action text,p_before jsonb default null,p_after jsonb default null
) returns uuid
language plpgsql security invoker set search_path = public, extensions, pg_temp
as $$
declare v_id uuid;
begin
  if p_business_id <> (select business_id from public.get_current_staff() limit 1) then raise exception 'business access denied'; end if;
  insert into public.avenize_audit_events(business_id,entity_type,entity_id,action,event_type,before_data,after_data,actor_id)
  values(p_business_id,p_entity_type,p_entity_id,p_action,p_entity_type || '.' || p_action,p_before,p_after,auth.uid()) returning id into v_id;
  return v_id;
end;
$$;
