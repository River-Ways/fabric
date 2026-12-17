-- Module gate: honour readiness, honour entitlement, and evaluate the REQUESTED business.
--
-- Three defects, all found by executing rather than reading:
--
-- 1. 'ready' was a literal true, so module_status was never consulted and the
--    two-flag gate (entitled AND ready) could not deny anything.
-- 2. Membership was resolved with `select business_id ... limit 1`, so a user
--    who belongs to more than one business (subsidiaries) was authorised against
--    whichever row came back first, not the business being asked about.
-- 3. A missing business_entitlements row meant v_features = NULL and
--    coalesce(NULL, true) = entitled: absence of data was read as permission.
--
-- Approved policy, with the measured production state behind it:
--   entitlements row missing            -> deny  (0 of 39 businesses lack a row)
--   module key present and false        -> deny  (explicit exclusion)
--   module key absent (e.g. {})         -> allow, reported entitlement_configured=false
--                                          (all 39 rows are {}, so treating an absent
--                                           key as exclusion would deny everything)
--   malformed features (not an object)  -> deny
--   module configured and not ready     -> deny
--   module not configured               -> allow, reported configured=false
--
-- The fresh chain defined this function as TABLE(...) while production defines
-- jsonb, so a guarded DROP is required before CREATE (return type cannot change
-- in place). No other object depends on the old signature (verified: the drop
-- succeeds), and grants are re-asserted below.
do $guard$
begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'can_access_module'
  ) then
    execute 'drop function public.can_access_module(uuid, text)';
  end if;
end
$guard$;

create or replace function public.can_access_module(p_business_id uuid, p_module_key text)
returns jsonb
language plpgsql
stable
security definer
set search_path = 'public', 'extensions', 'auth', 'storage', 'pg_temp'
as $function$
declare
  v_features   jsonb;
  v_has_row    boolean := false;
  v_entitled   boolean := false;
  v_ent_cfg    boolean := false;
  v_ready      boolean := true;
  v_has_status boolean := false;
  v_has_tier   boolean := false;
begin
  -- membership of the business actually being asked about
  if not exists (
    select 1 from public.get_current_staff() cs where cs.business_id = p_business_id
  ) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  select e.features into v_features
    from public.business_entitlements e where e.business_id = p_business_id;
  v_has_row := found;

  if not v_has_row then
    return jsonb_build_object(
      'can_access', false, 'entitled', false, 'ready', false,
      'configured', false, 'entitlement_configured', false,
      'reason', 'no_entitlement_record');
  end if;

  if v_features is not null and jsonb_typeof(v_features) <> 'object' then
    return jsonb_build_object(
      'can_access', false, 'entitled', false, 'ready', false,
      'configured', false, 'entitlement_configured', false,
      'reason', 'entitlement_malformed');
  end if;

  if v_features ? p_module_key then
    v_ent_cfg := true;
    begin
      v_entitled := (v_features ->> p_module_key)::boolean;
    exception when others then
      v_entitled := false;   -- unparseable value fails closed
    end;
  else
    v_entitled := true;      -- not configured at module granularity
  end if;

  select ms.ready into v_ready from public.module_status ms where ms.module_key = p_module_key;
  v_has_status := v_ready is not null;
  v_ready := coalesce(v_ready, true);

  select true into v_has_tier from public.module_plan_tiers mpt where mpt.module_key = p_module_key;

  return jsonb_build_object(
    'can_access', v_entitled and v_ready,
    'entitled',   v_entitled,
    'ready',      v_ready,
    'configured', coalesce(v_has_status,false) or coalesce(v_has_tier,false),
    'entitlement_configured', v_ent_cfg,
    'reason', case
                when not v_entitled then 'not_entitled'
                when not v_ready    then 'not_ready'
                else 'allowed'
              end
  );
end;
$function$;

revoke all on function public.can_access_module(uuid, text) from public, anon;
grant execute on function public.can_access_module(uuid, text) to authenticated, service_role;
