-- Satisfy the NOT NULL avenize_create_audit_event has always violated.
--
-- public.avenize_create_audit_event(uuid,text,uuid,text,jsonb,jsonb) was defined
-- in 20260909235950_thick_core_transaction_integrity.sql with the body
--
--   insert into public.avenize_audit_events(business_id,entity_type,entity_id,
--                                           action,before_data,after_data,actor_id)
--
-- It omits event_type, which 20260909234500_thick_core_finance_governance.sql
-- declared NOT NULL with no default:
--
--   create table if not exists public.avenize_audit_events (
--     id uuid primary key default gen_random_uuid(), business_id uuid,
--     actor_user_id uuid, event_type text not null, entity_type text, entity_id uuid, ...
--
-- MEASURED on the fresh chain:
--   select attnotnull, pg_get_expr(adbin,adrelid) from pg_attribute a
--     left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
--    where a.attrelid='public.avenize_audit_events'::regclass and a.attname='event_type';
--     -> notnull=t  default=(none)
--
-- so every call raises 23502 (null value in column "event_type" violates
-- not-null constraint). The RPC has no callers in the repository today, but it
-- is a registered "critical" contract object in
-- 20260822160000_contract_integrity_seed.sql, so leaving it permanently
-- unusable would leave that contract unsatisfiable.
--
-- Body, parameter list, defaults, security model and search_path are preserved
-- verbatim from 20260909235950. The only change is the event_type value. It is
-- derived as '<entity_type>.<action>' to match the convention
-- record_financial_audit uses, so the two sinks agree on shape.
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
