-- link_entities: claims-aware authorization contract.
--
-- WHY THIS EXISTS
-- zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql injects a raising
-- guard into every SECURITY DEFINER function that takes p_business_id and whose
-- body does not mention auth.uid()/is_business_member/assert_business_access.
-- link_entities deliberately uses a claims-aware model instead, so the injector
-- overwrote it and refused internal event-bus writers (test 16 J8 then raised
-- 42501 instead of observing "non-member writes nothing").
--
-- The injector now excludes link_entities by name and asserts the exclusion;
-- zzzzzzzzzzzzzzzzzzzzz_link_entities_claims_aware_guard.sql restores the body
-- on databases where the injector already ran.
--
-- WHAT THIS LOCKS
--   1. internal caller, no JWT ................. write succeeds
--   2. internal caller, role=service_role ...... write succeeds
--   3. authenticated member .................... write succeeds
--   4. authenticated non-member ................ no write (not an error)
--   5. anonymous ............................... cannot execute at all
--   6. unverifiable context (malformed / no
--      subject and no service role) ............ no write
-- It also asserts the function BODY still resolves membership rather than merely
-- reading claims, so a future migration cannot silently swap the guard for a
-- weaker one and still pass CI.
--
-- ISOLATION
-- The whole file runs in a transaction that is rolled back, so it leaves no
-- fixture rows behind (the audit trigger makes deleting a business unsafe; see
-- tests/database/09_trigger_field_resolution.sql for that hazard).

\set ON_ERROR_STOP on

begin;

do $guard$
declare
  v_sig      regprocedure := 'public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)'::regprocedure;
  v_src_body text;

  v_run      text := replace(gen_random_uuid()::text, '-', '');
  v_org      uuid;
  v_biz      uuid;
  v_other    uuid;
  v_member   uuid := gen_random_uuid();
  v_outsider uuid := gen_random_uuid();
  v_src      uuid := gen_random_uuid();
  v_tgt      uuid := gen_random_uuid();

  v_n        int;
  v_blocked  boolean;
begin
  if to_regprocedure('public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)') is null then
    raise exception 'FAIL: link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb) is missing';
  end if;

  -- -------------------------------------------------------------------------
  -- 0. Body invariants: claims are read AND membership is resolved.
  --    Reading claims alone is not authorization.
  -- -------------------------------------------------------------------------
  select prosrc into v_src_body from pg_proc where oid = v_sig;

  if v_src_body ~* 'assert_business_access' then
    raise exception 'FAIL: link_entities carries the injected raising guard again';
  end if;
  if v_src_body !~* 'request\.jwt\.claims' then
    raise exception 'FAIL: link_entities no longer inspects the JWT claims';
  end if;
  if v_src_body !~* 'get_current_staff' then
    raise exception 'FAIL: link_entities inspects claims but no longer resolves membership';
  end if;

  -- -------------------------------------------------------------------------
  -- Fixtures: one business with a member, one business whose owner is not a
  -- member of the first.
  -- -------------------------------------------------------------------------
  insert into public.organizations (name) values ('lent-org-' || v_run) returning id into v_org;
  insert into public.businesses (name, organization_id) values ('lent-biz-' || v_run, v_org) returning id into v_biz;
  insert into public.businesses (name, organization_id) values ('lent-other-' || v_run, v_org) returning id into v_other;

  insert into public.staff (business_id, user_id, email, name, full_name, role)
  values (v_biz, v_member, 'lent-member-' || v_run || '@example.com', 'm', 'Member', 'owner');
  insert into public.staff (business_id, user_id, email, name, full_name, role)
  values (v_other, v_outsider, 'lent-outsider-' || v_run || '@example.com', 'o', 'Outsider', 'owner');

  -- -------------------------------------------------------------------------
  -- 1. Internal caller, no JWT at all (triggers, cron, direct SQL).
  -- -------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 1 then
    raise exception 'FAIL 1: internal no-JWT writer was refused (edges=%)', v_n;
  end if;
  raise notice 'OK 1  internal caller with no JWT can write';
  delete from public.entity_relationships where business_id = v_biz;

  -- -------------------------------------------------------------------------
  -- 2. Internal caller presenting the service role (Edge Functions).
  -- -------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '{"role":"service_role"}', false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 1 then
    raise exception 'FAIL 2: service_role writer was refused (edges=%)', v_n;
  end if;
  raise notice 'OK 2  service_role caller can write';
  delete from public.entity_relationships where business_id = v_biz;

  -- -------------------------------------------------------------------------
  -- 3. Authenticated member of the target business.
  -- -------------------------------------------------------------------------
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_member, 'role', 'authenticated')::text,
    false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 1 then
    raise exception 'FAIL 3: authenticated member was refused (edges=%)', v_n;
  end if;
  raise notice 'OK 3  authenticated member can write';
  delete from public.entity_relationships where business_id = v_biz;

  -- -------------------------------------------------------------------------
  -- 4. Authenticated non-member: no write, and NOT an error (the documented
  --    contract that test 16 journey 8 relies on).
  -- -------------------------------------------------------------------------
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_outsider, 'role', 'authenticated')::text,
    false);
  begin
    perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  exception when others then
    raise exception 'FAIL 4: non-member raised % instead of writing nothing', sqlerrm;
  end;
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 0 then
    raise exception 'FAIL 4: non-member wrote a cross-tenant edge (edges=%)', v_n;
  end if;
  raise notice 'OK 4  authenticated non-member writes nothing';

  -- -------------------------------------------------------------------------
  -- 5. Anonymous: no EXECUTE at all.
  -- -------------------------------------------------------------------------
  if has_function_privilege('anon', v_sig, 'EXECUTE')
     or has_function_privilege('public', v_sig, 'EXECUTE') then
    raise exception 'FAIL 5: anon or PUBLIC holds EXECUTE on link_entities';
  end if;

  perform set_config('request.jwt.claims', '', false);
  v_blocked := false;
  begin
    execute 'set role anon';
    begin
      perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
    exception when insufficient_privilege then
      v_blocked := true;
    end;
    execute 'reset role';
  exception when others then
    execute 'reset role';
    raise;
  end;
  if not v_blocked then
    raise exception 'FAIL 5: an anonymous caller executed link_entities';
  end if;
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 0 then
    raise exception 'FAIL 5: an anonymous caller wrote an edge (edges=%)', v_n;
  end if;
  raise notice 'OK 5  anonymous caller cannot execute';

  -- -------------------------------------------------------------------------
  -- 6. Unverifiable authorization context must never be treated as internal.
  -- -------------------------------------------------------------------------
  -- 6a. Wrong-shaped JSON claims.
  perform set_config('request.jwt.claims', '"not-an-object"', false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 0 then
    raise exception 'FAIL 6a: malformed claims were treated as an internal caller';
  end if;

  -- 6b. Parseable claims with neither a subject nor a service role.
  perform set_config('request.jwt.claims', '{}', false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 0 then
    raise exception 'FAIL 6b: subject-less claims were treated as an internal caller';
  end if;

  -- 6c. A forged-looking role that is not the service role.
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', false);
  perform public.link_entities(v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);
  select count(*) into v_n from public.entity_relationships
   where business_id = v_biz and source_id = v_src;
  if v_n <> 0 then
    raise exception 'FAIL 6c: a role without a subject was treated as an internal caller';
  end if;
  raise notice 'OK 6  unverifiable authorization context never grants a write';

  perform set_config('request.jwt.claims', '', false);
  raise notice 'PASS: link_entities claims-aware authorization contract holds';
end
$guard$;

rollback;
