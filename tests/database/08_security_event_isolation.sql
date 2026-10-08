-- Session-lifecycle security: own-account event isolation.
--
-- Runs against the FULL migration chain so it exercises the real
-- security_audit_log, the real zzzb lockdown, and the real
-- my_security_events RPC. Locks the contract:
--   * a caller reads ONLY their own security events;
--   * another member's events are invisible, including pre-auth events that
--     carry no business_id and therefore cannot be scoped by a client policy;
--   * anon cannot execute the RPC;
--   * security_audit_log stays revoked from authenticated — the SECURITY
--     DEFINER RPC is the only access path, so this suite fails if anyone
--     "fixes" a permission problem by re-granting the table.
\set ON_ERROR_STOP on

-- ---------------------------------------------------------------- fixtures
-- Fixed identities so the script is re-runnable.
\set alice 'aaaa0000-0000-4000-8000-0000000000a1'
\set bob   'aaaa0000-0000-4000-8000-0000000000b1'

-- auth.users.email is unique, so clear any prior identity holding these
-- addresses before inserting (keeps the suite re-runnable).
delete from auth.users where email in ('sec-isolation-alice@example.com',
                                       'sec-isolation-bob@example.com');

insert into auth.users (id, email) values
  (:'alice', 'sec-isolation-alice@example.com'),
  (:'bob',   'sec-isolation-bob@example.com');

delete from public.security_audit_log where user_id in (:'alice', :'bob');

insert into public.security_audit_log (user_id, event_type, success, metadata) values
  (:'alice', 'login_success', true,  '{"ip":"1.1.1.1"}'),
  (:'alice', 'login_failed',  false, '{}'),
  (:'bob',   'login_success', true,  '{}');

-- ---------------------------------------------------- 1. caller isolation
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', :'alice', 'role', 'authenticated')::text, false);

do $$
declare v_n integer; v_foreign integer;
begin
  select count(*) into v_n from public.my_security_events(50);
  if v_n <> 2 then
    raise exception 'FAIL: alice should see exactly her 2 events, saw %', v_n;
  end if;

  -- Bob's event has no ip, so it is distinguishable from alice's success row.
  select count(*) into v_foreign
    from public.my_security_events(50) e
   where e.event_type = 'login_success' and e.metadata->>'ip' is null;
  if v_foreign <> 0 then
    raise exception 'FAIL: alice can see another user''s event (% rows)', v_foreign;
  end if;
end $$;
reset role;

-- ---------------------------------------------------- 2. the other direction
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', :'bob', 'role', 'authenticated')::text, false);

do $$
declare v_n integer;
begin
  select count(*) into v_n from public.my_security_events(50);
  if v_n <> 1 then
    raise exception 'FAIL: bob should see exactly his 1 event, saw %', v_n;
  end if;
end $$;
reset role;

-- ---------------------------------------------------- 3. anon is denied
do $$
begin
  if has_function_privilege('anon', 'public.my_security_events(integer)', 'EXECUTE') then
    raise exception 'FAIL: anon must not be able to execute my_security_events';
  end if;
  if not has_function_privilege('authenticated', 'public.my_security_events(integer)', 'EXECUTE') then
    raise exception 'FAIL: authenticated must be able to execute my_security_events';
  end if;
end $$;

-- ------------------------------- 4. the table stays revoked from clients
-- The SECURITY DEFINER RPC is the only access path. If a client can read the
-- table directly, the caller-scoping above is bypassable.
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', :'alice', 'role', 'authenticated')::text, false);

do $$
declare v_denied boolean := false;
begin
  begin
    perform count(*) from public.security_audit_log;
  exception when insufficient_privilege then
    v_denied := true;
  end;
  if not v_denied then
    raise exception 'FAIL: authenticated must not read security_audit_log directly';
  end if;
end $$;
reset role;

-- ---------------------------------------------------- 5. bound is enforced
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', :'alice', 'role', 'authenticated')::text, false);

do $$
declare v_n integer;
begin
  -- A caller cannot widen the window beyond the hard cap, and a zero/negative
  -- limit still returns at least one row rather than erroring.
  select count(*) into v_n from public.my_security_events(0);
  if v_n < 1 then
    raise exception 'FAIL: p_limit=0 must clamp to at least 1, returned %', v_n;
  end if;
end $$;
reset role;

select 'security event isolation: ALL CHECKS PASSED' as result;
