-- Public marketing lead intake: routing, abuse control and consent.
--
-- Locks the contract that makes the public enquiry form safe to run:
--   * anon can no longer write leads directly — the RPC is the only path;
--   * the destination tenant is resolved server-side, never by the browser;
--   * a bot that fills the honeypot stores nothing and is told nothing;
--   * a repeated address is rate limited instead of flooding the inbox;
--   * marketing consent is a recorded event with a consent-text version;
--   * unrouted enquiries are readable by a platform admin and by nobody else.
--
-- Runs against the full chain (needs 001/002/041/075/999 for leads,
-- auth_rate_limits and get_current_staff).
\set ON_ERROR_STOP on

\set alice 'bbbb0000-0000-4000-8000-0000000000a1'
\set bob   'bbbb0000-0000-4000-8000-0000000000b1'
\set biz_a 'cccc0000-0000-4000-8000-0000000000a1'
\set biz_b 'cccc0000-0000-4000-8000-0000000000b1'

create or replace function pg_temp.assert(p_cond boolean, p_msg text)
returns void language plpgsql as $a$
begin
  if p_cond is distinct from true then
    raise exception 'FAIL: %', p_msg;
  end if;
  raise notice 'PASS: %', p_msg;
end
$a$;

-- IP pseudonyms must use a private Vault-backed HMAC key, never plain MD5.
select pg_temp.assert(
  exists (
    select 1 from vault.decrypted_secrets
    where name = 'avenize_public_ip_hash_key'
      and length(decrypted_secret) >= 64
  ),
  'private IP HMAC key exists in Vault without exposing its value'
);
select pg_temp.assert(
select pg_temp.assert(
  NOT has_function_privilege('anon', 'public.public_ip_hmac(text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.public_ip_hmac(text)', 'EXECUTE'),
  'client roles cannot call the private IP HMAC helper'
);
  public.public_ip_hmac('203.0.113.42') ~ '^[0-9a-f]{64}$',
  'public IP pseudonym is a 256-bit HMAC'
);
select pg_temp.assert(
  public.public_ip_hmac('203.0.113.42') <> md5('203.0.113.42'),
  'public IP pseudonym does not fall back to unkeyed MD5'
);
delete from public.marketing_consent_events where email like 'lead-intake-%@example.com';
delete from public.leads where email like 'lead-intake-%@example.com';
delete from public.auth_rate_limits where identifier like 'email:lead-intake-%';
delete from public.auth_rate_limits where action in ('public_lead_email', 'public_lead_ip');
delete from public.staff where user_id in (:'alice', :'bob');
delete from auth.users where id in (:'alice', :'bob');
delete from public.businesses where id in (:'biz_a', :'biz_b');

insert into public.businesses (id, name) values
  (:'biz_a', 'Lead Intake Business A'),
  (:'biz_b', 'Lead Intake Business B');

insert into auth.users (id, email) values
  (:'alice', 'lead-intake-alice@example.com'),
  (:'bob',   'lead-intake-bob@example.com');

insert into public.staff (business_id, user_id, name, email, role) values
  (:'biz_a', :'alice', 'Alice A', 'lead-intake-alice@example.com', 'owner'),
  (:'biz_b', :'bob',   'Bob B',   'lead-intake-bob@example.com',   'owner');

-- The full chain grants this via 998; the minimal fixture chain does not.
grant select, insert on public.leads to authenticated;
select set_config('test.lead_biz_a', :'biz_a', false);
select set_config('test.lead_biz_b', :'biz_b', false);

-- Alice is the platform operator for the inbox case. The repository's
-- full-chain console allowlist is public.riverways_admins (email-based).
delete from public.riverways_admins where lower(email) = 'lead-intake-alice@example.com';
insert into public.riverways_admins (email, added_by)
values ('lead-intake-alice@example.com', 'ads-gate-test');

update public.platform_lead_routing
   set destination_business_id = null, accepts_leads = true, consent_text_version = 'test-1'
 where id = 'marketing';

-- ------------------------------------ 0a. staff self-read + tenant isolation
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as alice_own_staff from public.staff where user_id = :'alice' \gset
select count(*) as alice_sees_bob_staff from public.staff where user_id = :'bob' \gset
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as bob_own_staff from public.staff where user_id = :'bob' \gset
select count(*) as bob_sees_alice_staff from public.staff where user_id = :'alice' \gset
reset role;
select pg_temp.assert(:'alice_own_staff' = '1', 'staff member A can read their own staff record');
select pg_temp.assert(:'bob_own_staff' = '1', 'staff member B can read their own staff record');
select pg_temp.assert(:'alice_sees_bob_staff' = '0', 'business A cannot read business B staff');
select pg_temp.assert(:'bob_sees_alice_staff' = '0', 'business B cannot read business A staff');

-- ---------------------------------- 0. tenant insert isolation
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
do $tenant_insert$
begin
  begin
    insert into public.leads (business_id, full_name, email)
    values (current_setting('test.lead_biz_a')::uuid, 'Cross Tenant Writer', 'lead-intake-cross-tenant@example.com');
    raise exception 'FAIL: authenticated user inserted a lead into another business';
  exception when insufficient_privilege then
    raise notice 'PASS: cross-tenant lead insert is denied';
  end;
end
$tenant_insert$;
insert into public.leads (business_id, full_name, email)
values (current_setting('test.lead_biz_b')::uuid, 'Own Tenant Writer', 'lead-intake-own-tenant@example.com');
reset role;

-- ------------------------------------- 1. direct anon insert is denied
set role anon;
do $$
begin
  begin
    insert into public.leads (full_name, email) values ('Direct Writer', 'lead-intake-direct@example.com');
    raise exception 'FAIL: anon wrote a lead directly instead of through the RPC';
  exception when insufficient_privilege then
    raise notice 'PASS: anon direct insert is denied';
  end;
end $$;
reset role;

-- --------------------------- 2. anon submission is stored, unrouted
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Chioma Adeyemi',
  'company_name', 'Adeyemi Foods',
  'email', 'lead-intake-1@example.com',
  'phone', '08030000001',
  'message', 'We need invoicing and CRM.',
  'interested_in', 'finance',
  'source', 'website',
  'utm_source', 'google',
  'utm_campaign', 'launch-jan',
  'landing_path', '/pricing'
)) as res \gset
reset role;

select pg_temp.assert((:'res')::jsonb->>'ok' = 'true', 'anon submission accepted');
select pg_temp.assert((:'res')::jsonb->>'routed' = 'false', 'unrouted when no destination configured');
select pg_temp.assert((:'res')::jsonb->>'accepted' = 'true', 'submission reported accepted');

select l.business_id is null as unrouted,
       l.utm_campaign = 'launch-jan' as campaign_kept,
       l.marketing_opt_in = false as optin_default,
       l.source = 'website' as source_kept
  from public.leads l where l.id = ((:'res')::jsonb->>'lead_id')::uuid \gset

select pg_temp.assert(:'unrouted' = 't', 'unrouted lead carries no tenant');
select pg_temp.assert(:'campaign_kept' = 't', 'utm campaign stored');
select pg_temp.assert(:'optin_default' = 't', 'marketing opt-in defaults to false');
select pg_temp.assert(:'source_kept' = 't', 'source stored');

select count(*) as consent_rows from public.marketing_consent_events
 where email = 'lead-intake-1@example.com' \gset
select pg_temp.assert(:'consent_rows' = '0', 'no consent event without opt-in');

-- ------------------------------------------- 3. honeypot stores nothing
select count(*) as before_rows from public.leads \gset
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Spam Bot',
  'email', 'lead-intake-bot@example.com',
  'company_website', 'http://spam.example'
)) as honeypot \gset
reset role;
select count(*) as after_rows from public.leads \gset
select pg_temp.assert((:'honeypot')::jsonb->>'accepted' = 'false', 'honeypot reports not accepted');
select pg_temp.assert(:'before_rows' = :'after_rows', 'honeypot stores no lead');

-- ---------------------------------------- 4. invalid email is rejected
set role anon;
do $$
begin
  begin
    perform public.submit_public_lead(jsonb_build_object('full_name', 'No Email', 'email', 'not-an-email'));
    raise exception 'FAIL: invalid email was accepted';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'LEAD_INVALID_EMAIL' then
      raise exception 'FAIL: expected LEAD_INVALID_EMAIL, got %', sqlerrm;
    end if;
    raise notice 'PASS: invalid email rejected with LEAD_INVALID_EMAIL';
  end;
end $$;
reset role;

-- ------------------------------- 5. opt-in writes an auditable consent event
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Ngozi Eze',
  'email', 'lead-intake-optin@example.com',
  'marketing_opt_in', true
)) as optin \gset
reset role;
select pg_temp.assert((:'optin')::jsonb->>'accepted' = 'true', 'opt-in submission accepted');

select c.status, c.consent_text_version, c.purpose
  from public.marketing_consent_events c
 where c.email = 'lead-intake-optin@example.com' \gset
select pg_temp.assert(:'status' = 'granted', 'consent recorded as granted');
select pg_temp.assert(:'consent_text_version' = 'test-1', 'consent records the text version');
select pg_temp.assert(:'purpose' = 'marketing_email', 'consent records its purpose');

-- ------------------------------------------------ 6. rate limit engages
set role anon;
select public.submit_public_lead(jsonb_build_object('full_name','R1','email','lead-intake-rl@example.com')) as r1 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R2','email','lead-intake-rl@example.com')) as r2 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R3','email','lead-intake-rl@example.com')) as r3 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R4','email','lead-intake-rl@example.com')) as r4 \gset
reset role;
select pg_temp.assert((:'r1')::jsonb->>'ok' = 'true', 'first submission allowed');
select pg_temp.assert((:'r3')::jsonb->>'ok' = 'true', 'third submission allowed');
select pg_temp.assert((:'r4')::jsonb->>'ok' = 'false', 'fourth submission blocked');
select pg_temp.assert((:'r4')::jsonb->>'error' = 'LEAD_RATE_LIMITED', 'fourth submission reports LEAD_RATE_LIMITED');
select count(*) as rl_rows from public.leads where email = 'lead-intake-rl@example.com' \gset
select pg_temp.assert(:'rl_rows' = '3', 'only three leads stored for a limited address');

-- ------------------------- 7. routing is server-side and tenant-scoped
update public.platform_lead_routing set destination_business_id = :'biz_a' where id = 'marketing';

set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Routed Lead',
  'email', 'lead-intake-routed@example.com'
)) as routed \gset
reset role;
select pg_temp.assert((:'routed')::jsonb->>'routed' = 'true', 'submission reports routed');

select count(*) as routed_to_a from public.leads
 where email = 'lead-intake-routed@example.com' and business_id = :'biz_a' \gset
select pg_temp.assert(:'routed_to_a' = '1', 'destination tenant assigned server-side');

-- The browser cannot choose the tenant: a payload business_id is ignored.
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Tenant Spoofer',
  'email', 'lead-intake-spoof@example.com',
  'business_id', :'biz_b'
)) as spoof \gset
reset role;
select count(*) as spoof_to_b from public.leads
 where email = 'lead-intake-spoof@example.com' and business_id = :'biz_b' \gset
select pg_temp.assert(:'spoof_to_b' = '0', 'caller-supplied business_id is ignored');

-- Member of A sees the routed lead; member of B does not.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as a_sees from public.leads where email = 'lead-intake-routed@example.com' \gset
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as b_sees from public.leads where email = 'lead-intake-routed@example.com' \gset
reset role;
select pg_temp.assert(:'a_sees' = '1', 'destination member sees the routed lead');
select pg_temp.assert(:'b_sees' = '0', 'other tenant cannot see the routed lead');

-- ------------------------------------ 8. platform inbox for unrouted leads
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as inbox_non_admin from public.platform_marketing_leads(30, 200) \gset
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as inbox_admin from public.platform_marketing_leads(30, 200) \gset
reset role;
select pg_temp.assert(:'inbox_non_admin' = '0', 'non-admin sees no platform leads');
select pg_temp.assert((:'inbox_admin')::int > 0, 'Riverways platform admin sees unrouted leads');

-- A routed enquiry belongs to its tenant, not to the platform inbox.
select count(*) as inbox_routed
  from public.platform_marketing_leads(30, 200) l
 where l.email = 'lead-intake-routed@example.com' \gset
select pg_temp.assert(:'inbox_routed' = '0', 'routed enquiry is absent from the platform inbox');

-- The authenticated non-admin cannot bypass the RPC through direct table reads.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as direct_non_admin from public.leads where business_id is null \gset
reset role;
select pg_temp.assert(:'direct_non_admin' = '0', 'non-admin cannot directly read unrouted leads');

-- anon has no read path at all, even with the routing table empty.
set role anon;
do $$
begin
  begin
    perform public.platform_marketing_leads(30, 200);
    raise exception 'FAIL: anon executed the platform leads reader';
  exception when insufficient_privilege then
    raise notice 'PASS: anon cannot execute the platform leads reader';
  end;
end $$;
reset role;

-- ------------------------- 8b. the IP pseudonym is not kept on the lead
select count(*) as ip_on_lead from public.leads
 where email = 'lead-intake-1@example.com' and metadata ? 'ip_hash' \gset
select pg_temp.assert(:'ip_on_lead' = '0', 'lead record carries no IP pseudonym');

-- --------------------------------------- 9. intake can be closed safely
update public.platform_lead_routing set accepts_leads = false where id = 'marketing';
set role anon;
do $$
begin
  begin
    perform public.submit_public_lead(jsonb_build_object('full_name', 'Closed', 'email', 'lead-intake-closed@example.com'));
    raise exception 'FAIL: submission accepted while intake was closed';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'LEAD_INTAKE_CLOSED' then
      raise exception 'FAIL: expected LEAD_INTAKE_CLOSED, got %', sqlerrm;
    end if;
    raise notice 'PASS: closed intake refuses submissions with LEAD_INTAKE_CLOSED';
  end;
end $$;
reset role;

update public.platform_lead_routing set accepts_leads = true, destination_business_id = null where id = 'marketing';

-- Retention: a stale counter row must not survive the next submission.
insert into public.auth_rate_limits (identifier, action, attempts, last_attempted_at)
values ('ip:stale-pseudonym', 'public_lead_ip', 4, now() - interval '3 days')
on conflict (identifier, action) do update set last_attempted_at = excluded.last_attempted_at;

set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Retention Check',
  'email', 'lead-intake-retention@example.com'
)) as retention \gset
reset role;

select count(*) as stale_rows from public.auth_rate_limits
 where identifier = 'ip:stale-pseudonym' \gset
select pg_temp.assert(:'stale_rows' = '0', 'expired limiter rows are purged (no long-term visitor log)');

-- ----------------------- 9b. the grant matrix the form depends on
do $$
begin
  if not has_function_privilege('anon', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: anonymous visitors cannot submit';
  end if;
  raise notice 'PASS: anonymous visitors can submit';

  if not has_function_privilege('authenticated', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: a logged-in visitor cannot submit';
  end if;
  raise notice 'PASS: a logged-in visitor can submit';

  if not has_function_privilege('service_role', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: service role cannot submit';
  end if;
  raise notice 'PASS: service role can submit';

  if has_function_privilege('anon', 'public.platform_marketing_leads(integer,integer)', 'EXECUTE') then
    raise exception 'FAIL: anon can read the platform inbox';
  end if;
  raise notice 'PASS: anon cannot read the platform inbox';

  if not has_function_privilege('service_role', 'public.platform_marketing_leads(integer,integer)', 'EXECUTE') then
    raise exception 'FAIL: service role cannot read the platform inbox';
  end if;
  raise notice 'PASS: service role can read the platform inbox';
end $$;

-- ------------------- 9c. public failure telemetry is bounded and actionable
delete from public.platform_error_events
 where source_detail in ('onboarding.signup', 'onboarding.lead_capture');
delete from public.platform_incidents
 where trigger_key = 'onboarding.failure_count_15m'
   and status in ('open', 'investigating');

select set_config('request.headers', '{"x-forwarded-for":"198.51.100.98"}', false);
set role anon;
select (public.log_public_platform_failure('signup', gen_random_uuid())->>'ok') as signup_logged \gset
select (public.log_public_platform_failure('not_allowed', gen_random_uuid())->>'error') as invalid_failure_event \gset
reset role;
select pg_temp.assert(:'signup_logged' = 'true', 'public signup failure is logged');
select pg_temp.assert(:'invalid_failure_event' = 'INVALID_EVENT', 'public failure logger rejects arbitrary event names');

select count(*) as signup_events
  from public.platform_error_events
 where source_detail = 'onboarding.signup'
   and message = 'A signup request failed at the authentication boundary' \gset
select count(*) as signup_incidents
  from public.platform_incidents
 where trigger_key = 'onboarding.failure_count_15m'
   and status in ('open', 'investigating') \gset
select pg_temp.assert(:'signup_events' = '1', 'signup failure event contains no caller-supplied PII');
select pg_temp.assert(:'signup_incidents' = '1', 'signup failure opens an Ops incident immediately');

-- Ten public failure reports from one IP are accepted; the next is blocked.
select set_config('request.headers', '{"x-forwarded-for":"198.51.100.99"}', false);
set role anon;
do $failure_rate$
DECLARE
  i integer;
  result jsonb;
BEGIN
  FOR i IN 1..10 LOOP
    result := public.log_public_platform_failure('lead_capture', gen_random_uuid());
    IF result->>'ok' <> 'true' THEN
      RAISE EXCEPTION 'FAIL: public failure report % was unexpectedly blocked', i;
    END IF;
  END LOOP;
  result := public.log_public_platform_failure('lead_capture', gen_random_uuid());
  IF result->>'error' <> 'RATE_LIMITED' THEN
    RAISE EXCEPTION 'FAIL: public failure telemetry did not fail closed at its limit';
  END IF;
END
$failure_rate$;
reset role;

-- ------------------- 9d. payment failure opens a platform incident
insert into public.payment_transactions (
  business_id, user_id, provider_reference, status, amount_cents, currency,
  plan_code, billing_cycle
)
values (
  :'biz_b', :'bob', 'ads-gate-failure-' || gen_random_uuid()::text,
  'pending', 1000, 'NGN', 'starter', 'monthly'
)
returning id as failed_payment_id \gset

update public.payment_transactions
   set status = 'failed'
 where id = :'failed_payment_id';

select count(*) as payment_error_events
  from public.platform_error_events
 where client_event_id = :'failed_payment_id'
   and source_detail = 'payments.transaction_failed' \gset
select pg_temp.assert(:'payment_error_events' = '1', 'failed payment is recorded in the platform error feed');

select count(*) as payment_incidents
  from public.platform_incidents
 where trigger_key = 'payments.failure_count_5m'
   and status in ('open', 'investigating') \gset
select pg_temp.assert((:'payment_incidents')::int >= 1, 'failed payment opens a platform incident');

-- The Riverways Admin Errors/Alerts tab is the authorised alert destination.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select (public.riverways_error_center()->>'authorized') as bob_alert_access \gset
reset role;
select pg_temp.assert(:'bob_alert_access' = 'false', 'non-admin cannot read the platform alert feed');

set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select (public.riverways_error_center()->>'authorized') as alice_alert_access \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'message') as alert_has_message \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'business_id') as alert_has_business_id \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'source_detail') as alert_has_source \gset
reset role;
select pg_temp.assert(:'alice_alert_access' = 'true', 'Riverways admin can read the Ops alert feed');
select pg_temp.assert(:'alert_has_message' = 'false', 'Ops alert feed does not expose raw error messages');
select pg_temp.assert(:'alert_has_business_id' = 'false', 'Ops alert feed does not expose tenant identifiers');
select pg_temp.assert(:'alert_has_source' = 'true', 'Ops alert feed preserves source attribution');
select pg_temp.assert(:'overview_has_raw_errors' = 'false', 'Ops overview does not expose raw error messages or tenant identifiers');
select pg_temp.assert(:'overview_has_dependencies' = 'true', 'Ops overview reports dependency health against the deployed schema');

-- The evaluator must remain scheduled when pg_cron is installed.
select CASE WHEN to_regclass('cron.job') IS NULL THEN 1
            ELSE (select count(*) from cron.job where jobname = 'avenize-platform-alerts')
       END as alert_cron_count \gset
select pg_temp.assert((:'alert_cron_count')::int >= 1, 'platform alert evaluator cron is registered when pg_cron is available');

-- ------------------- 10. source breakdown stays a service-role metric
do $$
begin
  if to_regprocedure('public.platform_admin_lead_source_breakdown(integer)') is null then
    raise notice 'SKIP: source breakdown not present in this chain position';
    return;
  end if;

  if has_function_privilege('anon', 'public.platform_admin_lead_source_breakdown(integer)', 'EXECUTE') then
    raise exception 'FAIL: anon can execute the source breakdown';
  end if;
  raise notice 'PASS: anon cannot execute the source breakdown';

  if has_function_privilege('authenticated', 'public.platform_admin_lead_source_breakdown(integer)', 'EXECUTE') then
    raise exception 'FAIL: authenticated can execute the source breakdown';
  end if;
  raise notice 'PASS: authenticated cannot execute the source breakdown';
end $$;

-- Leave the environment as it was found.
delete from public.riverways_admins where lower(email) = 'lead-intake-alice@example.com';

select 'ALL PUBLIC LEAD INTAKE CHECKS PASSED' as result;
,
  'public IP pseudonym is a 256-bit HMAC'
);
select pg_temp.assert(
  public.public_ip_hmac('203.0.113.42') <> md5('203.0.113.42'),
  'public IP pseudonym does not fall back to unkeyed MD5'
);

-- ------------------------------------------------------------ fixtures
delete from public.marketing_consent_events where email like 'lead-intake-%@example.com';
delete from public.leads where email like 'lead-intake-%@example.com';
delete from public.auth_rate_limits where identifier like 'email:lead-intake-%';
delete from public.auth_rate_limits where action in ('public_lead_email', 'public_lead_ip');
delete from public.staff where user_id in (:'alice', :'bob');
delete from auth.users where id in (:'alice', :'bob');
delete from public.businesses where id in (:'biz_a', :'biz_b');

insert into public.businesses (id, name) values
  (:'biz_a', 'Lead Intake Business A'),
  (:'biz_b', 'Lead Intake Business B');

insert into auth.users (id, email) values
  (:'alice', 'lead-intake-alice@example.com'),
  (:'bob',   'lead-intake-bob@example.com');

insert into public.staff (business_id, user_id, name, email, role) values
  (:'biz_a', :'alice', 'Alice A', 'lead-intake-alice@example.com', 'owner'),
  (:'biz_b', :'bob',   'Bob B',   'lead-intake-bob@example.com',   'owner');

-- The full chain grants this via 998; the minimal fixture chain does not.
grant select, insert on public.leads to authenticated;
select set_config('test.lead_biz_a', :'biz_a', false);
select set_config('test.lead_biz_b', :'biz_b', false);

-- Alice is the platform operator for the inbox case. The repository's
-- full-chain console allowlist is public.riverways_admins (email-based).
delete from public.riverways_admins where lower(email) = 'lead-intake-alice@example.com';
insert into public.riverways_admins (email, added_by)
values ('lead-intake-alice@example.com', 'ads-gate-test');

update public.platform_lead_routing
   set destination_business_id = null, accepts_leads = true, consent_text_version = 'test-1'
 where id = 'marketing';

-- ------------------------------------ 0a. staff self-read + tenant isolation
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as alice_own_staff from public.staff where user_id = :'alice' \gset
select count(*) as alice_sees_bob_staff from public.staff where user_id = :'bob' \gset
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as bob_own_staff from public.staff where user_id = :'bob' \gset
select count(*) as bob_sees_alice_staff from public.staff where user_id = :'alice' \gset
reset role;
select pg_temp.assert(:'alice_own_staff' = '1', 'staff member A can read their own staff record');
select pg_temp.assert(:'bob_own_staff' = '1', 'staff member B can read their own staff record');
select pg_temp.assert(:'alice_sees_bob_staff' = '0', 'business A cannot read business B staff');
select pg_temp.assert(:'bob_sees_alice_staff' = '0', 'business B cannot read business A staff');

-- ---------------------------------- 0. tenant insert isolation
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
do $tenant_insert$
begin
  begin
    insert into public.leads (business_id, full_name, email)
    values (current_setting('test.lead_biz_a')::uuid, 'Cross Tenant Writer', 'lead-intake-cross-tenant@example.com');
    raise exception 'FAIL: authenticated user inserted a lead into another business';
  exception when insufficient_privilege then
    raise notice 'PASS: cross-tenant lead insert is denied';
  end;
end
$tenant_insert$;
insert into public.leads (business_id, full_name, email)
values (current_setting('test.lead_biz_b')::uuid, 'Own Tenant Writer', 'lead-intake-own-tenant@example.com');
reset role;

-- ------------------------------------- 1. direct anon insert is denied
set role anon;
do $$
begin
  begin
    insert into public.leads (full_name, email) values ('Direct Writer', 'lead-intake-direct@example.com');
    raise exception 'FAIL: anon wrote a lead directly instead of through the RPC';
  exception when insufficient_privilege then
    raise notice 'PASS: anon direct insert is denied';
  end;
end $$;
reset role;

-- --------------------------- 2. anon submission is stored, unrouted
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Chioma Adeyemi',
  'company_name', 'Adeyemi Foods',
  'email', 'lead-intake-1@example.com',
  'phone', '08030000001',
  'message', 'We need invoicing and CRM.',
  'interested_in', 'finance',
  'source', 'website',
  'utm_source', 'google',
  'utm_campaign', 'launch-jan',
  'landing_path', '/pricing'
)) as res \gset
reset role;

select pg_temp.assert((:'res')::jsonb->>'ok' = 'true', 'anon submission accepted');
select pg_temp.assert((:'res')::jsonb->>'routed' = 'false', 'unrouted when no destination configured');
select pg_temp.assert((:'res')::jsonb->>'accepted' = 'true', 'submission reported accepted');

select l.business_id is null as unrouted,
       l.utm_campaign = 'launch-jan' as campaign_kept,
       l.marketing_opt_in = false as optin_default,
       l.source = 'website' as source_kept
  from public.leads l where l.id = ((:'res')::jsonb->>'lead_id')::uuid \gset

select pg_temp.assert(:'unrouted' = 't', 'unrouted lead carries no tenant');
select pg_temp.assert(:'campaign_kept' = 't', 'utm campaign stored');
select pg_temp.assert(:'optin_default' = 't', 'marketing opt-in defaults to false');
select pg_temp.assert(:'source_kept' = 't', 'source stored');

select count(*) as consent_rows from public.marketing_consent_events
 where email = 'lead-intake-1@example.com' \gset
select pg_temp.assert(:'consent_rows' = '0', 'no consent event without opt-in');

-- ------------------------------------------- 3. honeypot stores nothing
select count(*) as before_rows from public.leads \gset
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Spam Bot',
  'email', 'lead-intake-bot@example.com',
  'company_website', 'http://spam.example'
)) as honeypot \gset
reset role;
select count(*) as after_rows from public.leads \gset
select pg_temp.assert((:'honeypot')::jsonb->>'accepted' = 'false', 'honeypot reports not accepted');
select pg_temp.assert(:'before_rows' = :'after_rows', 'honeypot stores no lead');

-- ---------------------------------------- 4. invalid email is rejected
set role anon;
do $$
begin
  begin
    perform public.submit_public_lead(jsonb_build_object('full_name', 'No Email', 'email', 'not-an-email'));
    raise exception 'FAIL: invalid email was accepted';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'LEAD_INVALID_EMAIL' then
      raise exception 'FAIL: expected LEAD_INVALID_EMAIL, got %', sqlerrm;
    end if;
    raise notice 'PASS: invalid email rejected with LEAD_INVALID_EMAIL';
  end;
end $$;
reset role;

-- ------------------------------- 5. opt-in writes an auditable consent event
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Ngozi Eze',
  'email', 'lead-intake-optin@example.com',
  'marketing_opt_in', true
)) as optin \gset
reset role;
select pg_temp.assert((:'optin')::jsonb->>'accepted' = 'true', 'opt-in submission accepted');

select c.status, c.consent_text_version, c.purpose
  from public.marketing_consent_events c
 where c.email = 'lead-intake-optin@example.com' \gset
select pg_temp.assert(:'status' = 'granted', 'consent recorded as granted');
select pg_temp.assert(:'consent_text_version' = 'test-1', 'consent records the text version');
select pg_temp.assert(:'purpose' = 'marketing_email', 'consent records its purpose');

-- ------------------------------------------------ 6. rate limit engages
set role anon;
select public.submit_public_lead(jsonb_build_object('full_name','R1','email','lead-intake-rl@example.com')) as r1 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R2','email','lead-intake-rl@example.com')) as r2 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R3','email','lead-intake-rl@example.com')) as r3 \gset
select public.submit_public_lead(jsonb_build_object('full_name','R4','email','lead-intake-rl@example.com')) as r4 \gset
reset role;
select pg_temp.assert((:'r1')::jsonb->>'ok' = 'true', 'first submission allowed');
select pg_temp.assert((:'r3')::jsonb->>'ok' = 'true', 'third submission allowed');
select pg_temp.assert((:'r4')::jsonb->>'ok' = 'false', 'fourth submission blocked');
select pg_temp.assert((:'r4')::jsonb->>'error' = 'LEAD_RATE_LIMITED', 'fourth submission reports LEAD_RATE_LIMITED');
select count(*) as rl_rows from public.leads where email = 'lead-intake-rl@example.com' \gset
select pg_temp.assert(:'rl_rows' = '3', 'only three leads stored for a limited address');

-- ------------------------- 7. routing is server-side and tenant-scoped
update public.platform_lead_routing set destination_business_id = :'biz_a' where id = 'marketing';

set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Routed Lead',
  'email', 'lead-intake-routed@example.com'
)) as routed \gset
reset role;
select pg_temp.assert((:'routed')::jsonb->>'routed' = 'true', 'submission reports routed');

select count(*) as routed_to_a from public.leads
 where email = 'lead-intake-routed@example.com' and business_id = :'biz_a' \gset
select pg_temp.assert(:'routed_to_a' = '1', 'destination tenant assigned server-side');

-- The browser cannot choose the tenant: a payload business_id is ignored.
set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Tenant Spoofer',
  'email', 'lead-intake-spoof@example.com',
  'business_id', :'biz_b'
)) as spoof \gset
reset role;
select count(*) as spoof_to_b from public.leads
 where email = 'lead-intake-spoof@example.com' and business_id = :'biz_b' \gset
select pg_temp.assert(:'spoof_to_b' = '0', 'caller-supplied business_id is ignored');

-- Member of A sees the routed lead; member of B does not.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as a_sees from public.leads where email = 'lead-intake-routed@example.com' \gset
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as b_sees from public.leads where email = 'lead-intake-routed@example.com' \gset
reset role;
select pg_temp.assert(:'a_sees' = '1', 'destination member sees the routed lead');
select pg_temp.assert(:'b_sees' = '0', 'other tenant cannot see the routed lead');

-- ------------------------------------ 8. platform inbox for unrouted leads
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as inbox_non_admin from public.platform_marketing_leads(30, 200) \gset
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select count(*) as inbox_admin from public.platform_marketing_leads(30, 200) \gset
reset role;
select pg_temp.assert(:'inbox_non_admin' = '0', 'non-admin sees no platform leads');
select pg_temp.assert((:'inbox_admin')::int > 0, 'Riverways platform admin sees unrouted leads');

-- A routed enquiry belongs to its tenant, not to the platform inbox.
select count(*) as inbox_routed
  from public.platform_marketing_leads(30, 200) l
 where l.email = 'lead-intake-routed@example.com' \gset
select pg_temp.assert(:'inbox_routed' = '0', 'routed enquiry is absent from the platform inbox');

-- The authenticated non-admin cannot bypass the RPC through direct table reads.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select count(*) as direct_non_admin from public.leads where business_id is null \gset
reset role;
select pg_temp.assert(:'direct_non_admin' = '0', 'non-admin cannot directly read unrouted leads');

-- anon has no read path at all, even with the routing table empty.
set role anon;
do $$
begin
  begin
    perform public.platform_marketing_leads(30, 200);
    raise exception 'FAIL: anon executed the platform leads reader';
  exception when insufficient_privilege then
    raise notice 'PASS: anon cannot execute the platform leads reader';
  end;
end $$;
reset role;

-- ------------------------- 8b. the IP pseudonym is not kept on the lead
select count(*) as ip_on_lead from public.leads
 where email = 'lead-intake-1@example.com' and metadata ? 'ip_hash' \gset
select pg_temp.assert(:'ip_on_lead' = '0', 'lead record carries no IP pseudonym');

-- --------------------------------------- 9. intake can be closed safely
update public.platform_lead_routing set accepts_leads = false where id = 'marketing';
set role anon;
do $$
begin
  begin
    perform public.submit_public_lead(jsonb_build_object('full_name', 'Closed', 'email', 'lead-intake-closed@example.com'));
    raise exception 'FAIL: submission accepted while intake was closed';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'LEAD_INTAKE_CLOSED' then
      raise exception 'FAIL: expected LEAD_INTAKE_CLOSED, got %', sqlerrm;
    end if;
    raise notice 'PASS: closed intake refuses submissions with LEAD_INTAKE_CLOSED';
  end;
end $$;
reset role;

update public.platform_lead_routing set accepts_leads = true, destination_business_id = null where id = 'marketing';

-- Retention: a stale counter row must not survive the next submission.
insert into public.auth_rate_limits (identifier, action, attempts, last_attempted_at)
values ('ip:stale-pseudonym', 'public_lead_ip', 4, now() - interval '3 days')
on conflict (identifier, action) do update set last_attempted_at = excluded.last_attempted_at;

set role anon;
select public.submit_public_lead(jsonb_build_object(
  'full_name', 'Retention Check',
  'email', 'lead-intake-retention@example.com'
)) as retention \gset
reset role;

select count(*) as stale_rows from public.auth_rate_limits
 where identifier = 'ip:stale-pseudonym' \gset
select pg_temp.assert(:'stale_rows' = '0', 'expired limiter rows are purged (no long-term visitor log)');

-- ----------------------- 9b. the grant matrix the form depends on
do $$
begin
  if not has_function_privilege('anon', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: anonymous visitors cannot submit';
  end if;
  raise notice 'PASS: anonymous visitors can submit';

  if not has_function_privilege('authenticated', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: a logged-in visitor cannot submit';
  end if;
  raise notice 'PASS: a logged-in visitor can submit';

  if not has_function_privilege('service_role', 'public.submit_public_lead(jsonb)', 'EXECUTE') then
    raise exception 'FAIL: service role cannot submit';
  end if;
  raise notice 'PASS: service role can submit';

  if has_function_privilege('anon', 'public.platform_marketing_leads(integer,integer)', 'EXECUTE') then
    raise exception 'FAIL: anon can read the platform inbox';
  end if;
  raise notice 'PASS: anon cannot read the platform inbox';

  if not has_function_privilege('service_role', 'public.platform_marketing_leads(integer,integer)', 'EXECUTE') then
    raise exception 'FAIL: service role cannot read the platform inbox';
  end if;
  raise notice 'PASS: service role can read the platform inbox';
end $$;

-- ------------------- 9c. public failure telemetry is bounded and actionable
delete from public.platform_error_events
 where source_detail in ('onboarding.signup', 'onboarding.lead_capture');
delete from public.platform_incidents
 where trigger_key = 'onboarding.failure_count_15m'
   and status in ('open', 'investigating');

select set_config('request.headers', '{"x-forwarded-for":"198.51.100.98"}', false);
set role anon;
select (public.log_public_platform_failure('signup', gen_random_uuid())->>'ok') as signup_logged \gset
select (public.log_public_platform_failure('not_allowed', gen_random_uuid())->>'error') as invalid_failure_event \gset
reset role;
select pg_temp.assert(:'signup_logged' = 'true', 'public signup failure is logged');
select pg_temp.assert(:'invalid_failure_event' = 'INVALID_EVENT', 'public failure logger rejects arbitrary event names');

select count(*) as signup_events
  from public.platform_error_events
 where source_detail = 'onboarding.signup'
   and message = 'A signup request failed at the authentication boundary' \gset
select count(*) as signup_incidents
  from public.platform_incidents
 where trigger_key = 'onboarding.failure_count_15m'
   and status in ('open', 'investigating') \gset
select pg_temp.assert(:'signup_events' = '1', 'signup failure event contains no caller-supplied PII');
select pg_temp.assert(:'signup_incidents' = '1', 'signup failure opens an Ops incident immediately');

-- Ten public failure reports from one IP are accepted; the next is blocked.
select set_config('request.headers', '{"x-forwarded-for":"198.51.100.99"}', false);
set role anon;
do $failure_rate$
DECLARE
  i integer;
  result jsonb;
BEGIN
  FOR i IN 1..10 LOOP
    result := public.log_public_platform_failure('lead_capture', gen_random_uuid());
    IF result->>'ok' <> 'true' THEN
      RAISE EXCEPTION 'FAIL: public failure report % was unexpectedly blocked', i;
    END IF;
  END LOOP;
  result := public.log_public_platform_failure('lead_capture', gen_random_uuid());
  IF result->>'error' <> 'RATE_LIMITED' THEN
    RAISE EXCEPTION 'FAIL: public failure telemetry did not fail closed at its limit';
  END IF;
END
$failure_rate$;
reset role;

-- ------------------- 9d. payment failure opens a platform incident
insert into public.payment_transactions (
  business_id, user_id, provider_reference, status, amount_cents, currency,
  plan_code, billing_cycle
)
values (
  :'biz_b', :'bob', 'ads-gate-failure-' || gen_random_uuid()::text,
  'pending', 1000, 'NGN', 'starter', 'monthly'
)
returning id as failed_payment_id \gset

update public.payment_transactions
   set status = 'failed'
 where id = :'failed_payment_id';

select count(*) as payment_error_events
  from public.platform_error_events
 where client_event_id = :'failed_payment_id'
   and source_detail = 'payments.transaction_failed' \gset
select pg_temp.assert(:'payment_error_events' = '1', 'failed payment is recorded in the platform error feed');

select count(*) as payment_incidents
  from public.platform_incidents
 where trigger_key = 'payments.failure_count_5m'
   and status in ('open', 'investigating') \gset
select pg_temp.assert((:'payment_incidents')::int >= 1, 'failed payment opens a platform incident');

-- The Riverways Admin Errors/Alerts tab is the authorised alert destination.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'bob', 'email', 'lead-intake-bob@example.com', 'role', 'authenticated')::text, false);
select (public.riverways_error_center()->>'authorized') as bob_alert_access \gset
reset role;
select pg_temp.assert(:'bob_alert_access' = 'false', 'non-admin cannot read the platform alert feed');

set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', :'alice', 'email', 'lead-intake-alice@example.com', 'role', 'authenticated')::text, false);
select (public.riverways_error_center()->>'authorized') as alice_alert_access \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'message') as alert_has_message \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'business_id') as alert_has_business_id \gset
select (public.riverways_error_center()->'recent_errors'->0 ? 'source_detail') as alert_has_source \gset
reset role;
select pg_temp.assert(:'alice_alert_access' = 'true', 'Riverways admin can read the Ops alert feed');
select pg_temp.assert(:'alert_has_message' = 'false', 'Ops alert feed does not expose raw error messages');
select pg_temp.assert(:'alert_has_business_id' = 'false', 'Ops alert feed does not expose tenant identifiers');
select pg_temp.assert(:'alert_has_source' = 'true', 'Ops alert feed preserves source attribution');
select pg_temp.assert(:'overview_has_raw_errors' = 'false', 'Ops overview does not expose raw error messages or tenant identifiers');
select pg_temp.assert(:'overview_has_dependencies' = 'true', 'Ops overview reports dependency health against the deployed schema');

-- The evaluator must remain scheduled when pg_cron is installed.
select CASE WHEN to_regclass('cron.job') IS NULL THEN 1
            ELSE (select count(*) from cron.job where jobname = 'avenize-platform-alerts')
       END as alert_cron_count \gset
select pg_temp.assert((:'alert_cron_count')::int >= 1, 'platform alert evaluator cron is registered when pg_cron is available');

-- ------------------- 10. source breakdown stays a service-role metric
do $$
begin
  if to_regprocedure('public.platform_admin_lead_source_breakdown(integer)') is null then
    raise notice 'SKIP: source breakdown not present in this chain position';
    return;
  end if;

  if has_function_privilege('anon', 'public.platform_admin_lead_source_breakdown(integer)', 'EXECUTE') then
    raise exception 'FAIL: anon can execute the source breakdown';
  end if;
  raise notice 'PASS: anon cannot execute the source breakdown';

  if has_function_privilege('authenticated', 'public.platform_admin_lead_source_breakdown(integer)', 'EXECUTE') then
    raise exception 'FAIL: authenticated can execute the source breakdown';
  end if;
  raise notice 'PASS: authenticated cannot execute the source breakdown';
end $$;

-- Leave the environment as it was found.
delete from public.riverways_admins where lower(email) = 'lead-intake-alice@example.com';

select 'ALL PUBLIC LEAD INTAKE CHECKS PASSED' as result;
