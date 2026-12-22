-- CRM tenant isolation and ownership acceptance.
--
-- WHY THIS EXISTS
-- An external review of a candidate CRM foundation raised three blocking
-- classes: ownership could be reassigned outside the authorization rules,
-- a definer function could act on another tenant's lead, and public intake
-- could manipulate response measurements. That patch is not in this tree, so
-- those exact findings cannot be corrected here. The classes it named ARE
-- present in the shipped CRM, which is what this suite proves and pins:
--
--   * deals.owner_id, deals.contact_id, contacts.lead_id and leads.assigned_to
--     are plain foreign keys with no tenant constraint, and every CRM policy
--     checks membership only. A member of business A can therefore point a
--     record at staff, contacts or leads belonging to business B.
--   * leads had `leads_public_insert` WITH CHECK (true) for anon AND
--     authenticated, so any signed-in user of any business could insert a lead
--     into any other business with any status or timestamp.
--   * create_lead_request updated a lead by id without a business predicate.
--     It is currently safe only because an earlier membership check pins the
--     business; the update itself proves nothing.
--
-- Every assertion reads PERSISTED rows after the attempt, not just the outcome
-- of the statement: "the write raised" and "the database is correct" are
-- different claims. Each negative case is paired with a positive control so a
-- policy that blocks everything cannot pass this suite.
--
-- Run with:
--   psql -v ON_ERROR_STOP=1 -f tests/database/46_crm_tenant_ownership_acceptance.sql
--
-- Fixtures are created per run (unique suffix), so the suite is re-runnable.
-- Teardown is avoided for the same reason as 09/45: audit triggers write rows
-- that reference the business being deleted.

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------- fixtures
do $fix$
declare
  v_org uuid; v_biz uuid; v_other_org uuid; v_other_biz uuid;
  v_user_owner uuid; v_user_staff uuid; v_user_other uuid; v_user_third uuid;
  v_owner uuid; v_staff uuid; v_other_owner uuid; v_third uuid;
  v_deal uuid; v_contact uuid; v_other_contact uuid; v_lead uuid; v_other_lead uuid;
  v_run text := substr(gen_random_uuid()::text, 1, 8);
begin
  insert into public.organizations (name) values ('crmsec-co-' || v_run) returning id into v_org;
  insert into public.businesses (name, organization_id)
  values ('crmsec-biz-' || v_run, v_org) returning id into v_biz;
  insert into public.organizations (name) values ('crmsec-other-' || v_run) returning id into v_other_org;
  insert into public.businesses (name, organization_id)
  values ('crmsec-other-biz-' || v_run, v_other_org) returning id into v_other_biz;

  insert into auth.users (id, email) values (gen_random_uuid(), 'crmsec-owner-' || v_run || '@example.test') returning id into v_user_owner;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_biz, v_user_owner, 'CRM Owner', 'crmsec-owner-' || v_run || '@example.test', 'owner')
  returning id into v_owner;

  insert into auth.users (id, email) values (gen_random_uuid(), 'crmsec-staff-' || v_run || '@example.test') returning id into v_user_staff;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_biz, v_user_staff, 'CRM Staff', 'crmsec-staff-' || v_run || '@example.test', 'staff')
  returning id into v_staff;

  insert into auth.users (id, email) values (gen_random_uuid(), 'crmsec-third-' || v_run || '@example.test') returning id into v_user_third;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_biz, v_user_third, 'CRM Third', 'crmsec-third-' || v_run || '@example.test', 'staff')
  returning id into v_third;

  insert into auth.users (id, email) values (gen_random_uuid(), 'crmsec-other-' || v_run || '@example.test') returning id into v_user_other;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_other_biz, v_user_other, 'Other Tenant Owner', 'crmsec-other-' || v_run || '@example.test', 'owner')
  returning id into v_other_owner;

  insert into public.contacts (business_id, name, email)
  values (v_biz, 'Contact A', 'crmsec-ca-' || v_run || '@example.test') returning id into v_contact;
  insert into public.contacts (business_id, name, email)
  values (v_other_biz, 'Contact B', 'crmsec-cb-' || v_run || '@example.test') returning id into v_other_contact;

  insert into public.leads (business_id, full_name, email)
  values (v_biz, 'Lead A', 'crmsec-la-' || v_run || '@example.test') returning id into v_lead;
  insert into public.leads (business_id, full_name, email)
  values (v_other_biz, 'Lead B', 'crmsec-lb-' || v_run || '@example.test') returning id into v_other_lead;

  insert into public.deals (business_id, title, value, stage, owner_id, contact_id)
  values (v_biz, 'Deal A', 1000, 'prospect', v_owner, v_contact) returning id into v_deal;

  perform set_config('crmsec.biz', v_biz::text, false);
  perform set_config('crmsec.other_biz', v_other_biz::text, false);
  perform set_config('crmsec.user_owner', v_user_owner::text, false);
  perform set_config('crmsec.user_staff', v_user_staff::text, false);
  perform set_config('crmsec.user_third', v_user_third::text, false);
  perform set_config('crmsec.user_other', v_user_other::text, false);
  perform set_config('crmsec.owner', v_owner::text, false);
  perform set_config('crmsec.staff', v_staff::text, false);
  perform set_config('crmsec.third', v_third::text, false);
  perform set_config('crmsec.other_owner', v_other_owner::text, false);
  perform set_config('crmsec.deal', v_deal::text, false);
  perform set_config('crmsec.contact', v_contact::text, false);
  perform set_config('crmsec.other_contact', v_other_contact::text, false);
  perform set_config('crmsec.lead', v_lead::text, false);
  perform set_config('crmsec.other_lead', v_other_lead::text, false);
end
$fix$;

-- ============================================================
-- A1. A deal cannot be created owned by another tenant's staff.
-- ============================================================
do $a1$
declare
  v_rejected boolean := false;
  v_leaked int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.deals (business_id, title, value, stage, owner_id)
    values (current_setting('crmsec.biz')::uuid, 'A1 cross-tenant owner', 500, 'prospect',
            current_setting('crmsec.other_owner')::uuid);
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select count(*) into v_leaked from public.deals
   where title = 'A1 cross-tenant owner'
     and owner_id = current_setting('crmsec.other_owner')::uuid;
  if v_leaked > 0 then
    raise exception 'A1 FAILED: a deal persisted with an owner from another business (% rows)', v_leaked;
  end if;
  if not v_rejected then
    raise exception 'A1 FAILED: cross-business owner assignment was accepted';
  end if;
  raise notice 'OK  A1 cross-tenant deal owner rejected, nothing persisted';
end
$a1$;

-- ============================================================
-- A2. An existing deal cannot have its owner reassigned to another tenant.
-- ============================================================
do $a2$
declare
  v_rejected boolean := false;
  v_owner uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    update public.deals set owner_id = current_setting('crmsec.other_owner')::uuid
     where id = current_setting('crmsec.deal')::uuid;
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select owner_id into v_owner from public.deals where id = current_setting('crmsec.deal')::uuid;
  if v_owner is distinct from current_setting('crmsec.owner')::uuid then
    raise exception 'A2 FAILED: deal owner changed to % despite the cross-tenant attempt', v_owner;
  end if;
  if not v_rejected then
    raise exception 'A2 FAILED: cross-business ownership transfer was accepted';
  end if;
  raise notice 'OK  A2 cross-tenant ownership transfer rejected, owner unchanged';
end
$a2$;

-- ============================================================
-- A3. A deal cannot link a contact that belongs to another business.
-- ============================================================
do $a3$
declare
  v_rejected boolean := false;
  v_contact uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    update public.deals set contact_id = current_setting('crmsec.other_contact')::uuid
     where id = current_setting('crmsec.deal')::uuid;
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select contact_id into v_contact from public.deals where id = current_setting('crmsec.deal')::uuid;
  if v_contact is distinct from current_setting('crmsec.contact')::uuid then
    raise exception 'A3 FAILED: deal linked a contact from another business (%)', v_contact;
  end if;
  if not v_rejected then
    raise exception 'A3 FAILED: cross-business contact link was accepted';
  end if;
  raise notice 'OK  A3 cross-tenant contact link rejected, contact unchanged';
end
$a3$;

-- ============================================================
-- A4. A contact cannot link a lead that belongs to another business.
-- ============================================================
do $a4$
declare
  v_rejected boolean := false;
  v_lead uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    update public.contacts set lead_id = current_setting('crmsec.other_lead')::uuid
     where id = current_setting('crmsec.contact')::uuid;
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select lead_id into v_lead from public.contacts where id = current_setting('crmsec.contact')::uuid;
  if v_lead is not null then
    raise exception 'A4 FAILED: contact linked a lead from another business (%)', v_lead;
  end if;
  if not v_rejected then
    raise exception 'A4 FAILED: cross-business lead link was accepted';
  end if;
  raise notice 'OK  A4 cross-tenant lead link rejected, lead_id unchanged';
end
$a4$;

-- ============================================================
-- A5. A signed-in user cannot insert a lead into another business.
-- ============================================================
do $a5$
declare
  v_rejected boolean := false;
  v_before int;
  v_after int;
begin
  select count(*) into v_before from public.leads
   where business_id = current_setting('crmsec.other_biz')::uuid;

  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.leads (business_id, full_name, email, status, created_at, converted_at)
    values (current_setting('crmsec.other_biz')::uuid, 'A5 injected', 'crmsec-a5@example.test',
            'converted', '2020-01-01', '2020-01-02');
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select count(*) into v_after from public.leads
   where business_id = current_setting('crmsec.other_biz')::uuid;
  if v_after <> v_before then
    raise exception 'A5 FAILED: % lead(s) were injected into another business', v_after - v_before;
  end if;
  if not v_rejected then
    raise exception 'A5 FAILED: cross-business lead insert was accepted';
  end if;
  raise notice 'OK  A5 cross-tenant lead insert rejected, target tenant unchanged';
end
$a5$;

-- ============================================================
-- A6. A lead cannot be assigned to staff of another business.
-- ============================================================
do $a6$
declare
  v_rejected boolean := false;
  v_assigned uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    update public.leads set assigned_to = current_setting('crmsec.other_owner')::uuid
     where id = current_setting('crmsec.lead')::uuid;
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select assigned_to into v_assigned from public.leads where id = current_setting('crmsec.lead')::uuid;
  if v_assigned is not null then
    raise exception 'A6 FAILED: lead assigned to another tenant''s staff (%)', v_assigned;
  end if;
  if not v_rejected then
    raise exception 'A6 FAILED: cross-business lead assignment was accepted';
  end if;
  raise notice 'OK  A6 cross-tenant lead assignment rejected, assignee unchanged';
end
$a6$;

-- ============================================================
-- A7. A record owner without authority cannot hand the record to a colleague.
-- A plain staff member may take a deal (self-assign) but not give it away.
-- ============================================================
do $a7$
declare
  v_rejected boolean := false;
  v_owner uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_staff'))::text, true);
  execute 'set local role authenticated';
  -- self-assign is legitimate
  update public.deals set owner_id = current_setting('crmsec.staff')::uuid
   where id = current_setting('crmsec.deal')::uuid;
  begin
    update public.deals set owner_id = current_setting('crmsec.third')::uuid
     where id = current_setting('crmsec.deal')::uuid;
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select owner_id into v_owner from public.deals where id = current_setting('crmsec.deal')::uuid;
  if v_owner is distinct from current_setting('crmsec.staff')::uuid then
    raise exception 'A7 FAILED: ownership moved to % without authority', v_owner;
  end if;
  if not v_rejected then
    raise exception 'A7 FAILED: an ordinary staff member transferred ownership to a colleague';
  end if;
  raise notice 'OK  A7 self-assignment allowed, unauthorized transfer rejected';
end
$a7$;

-- ============================================================
-- A8. Positive control: an owner/admin may transfer ownership in-tenant,
--     and a staff member may release ownership.
-- ============================================================
do $a8$
declare
  v_owner uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  update public.deals set owner_id = current_setting('crmsec.third')::uuid
   where id = current_setting('crmsec.deal')::uuid;
  execute 'reset role';

  select owner_id into v_owner from public.deals where id = current_setting('crmsec.deal')::uuid;
  if v_owner is distinct from current_setting('crmsec.third')::uuid then
    raise exception 'A8 FAILED: an owner could not transfer ownership in-tenant (%)', v_owner;
  end if;

  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_staff'))::text, true);
  execute 'set local role authenticated';
  update public.deals set owner_id = null where id = current_setting('crmsec.deal')::uuid;
  execute 'reset role';

  select owner_id into v_owner from public.deals where id = current_setting('crmsec.deal')::uuid;
  if v_owner is not null then
    raise exception 'A8 FAILED: releasing ownership was blocked (%)', v_owner;
  end if;
  raise notice 'OK  A8 in-tenant transfer by an owner and release by staff both persist';
end
$a8$;

-- ============================================================
-- A9. A definer RPC cannot act on another tenant's lead, and the lead's
--     status must be untouched afterwards.
-- ============================================================
do $a9$
declare
  v_rejected boolean := false;
  v_status text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  begin
    perform public.create_lead_request(
      current_setting('crmsec.other_lead')::uuid, 'callback', 'A9 cross-tenant request');
  exception when others then v_rejected := true;
  end;
  execute 'reset role';

  select status into v_status from public.leads where id = current_setting('crmsec.other_lead')::uuid;
  if v_status is distinct from 'new' then
    raise exception 'A9 FAILED: another tenant''s lead status became %', v_status;
  end if;
  if not v_rejected then
    raise exception 'A9 FAILED: create_lead_request acted on another tenant''s lead';
  end if;
  raise notice 'OK  A9 cross-tenant lead RPC rejected, foreign lead untouched';
end
$a9$;

-- ============================================================
-- A10. Positive control: the same RPC works on the caller's own lead.
-- ============================================================
do $a10$
declare
  v_status text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_owner'))::text, true);
  execute 'set local role authenticated';
  perform public.create_lead_request(
    current_setting('crmsec.lead')::uuid, 'callback', 'A10 own-tenant request');
  execute 'reset role';

  select status into v_status from public.leads where id = current_setting('crmsec.lead')::uuid;
  if v_status is distinct from 'contacted' then
    raise exception 'A10 FAILED: own lead status is % (expected contacted)', v_status;
  end if;
  raise notice 'OK  A10 own-tenant lead request still advances the funnel';
end
$a10$;

-- ============================================================
-- A11. Positive control: a staff member can still create a lead in their own
--      business, and a deal can still be created with a local owner.
-- ============================================================
do $a11$
declare
  v_lead int;
  v_deal int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('crmsec.user_staff'))::text, true);
  execute 'set local role authenticated';
  insert into public.leads (business_id, full_name, email)
  values (current_setting('crmsec.biz')::uuid, 'A11 own lead', 'crmsec-a11@example.test');
  insert into public.deals (business_id, title, value, stage, owner_id)
  values (current_setting('crmsec.biz')::uuid, 'A11 own deal', 250, 'prospect',
          current_setting('crmsec.staff')::uuid);
  execute 'reset role';

  select count(*) into v_lead from public.leads
   where email = 'crmsec-a11@example.test' and business_id = current_setting('crmsec.biz')::uuid;
  select count(*) into v_deal from public.deals
   where title = 'A11 own deal' and owner_id = current_setting('crmsec.staff')::uuid;
  if v_lead <> 1 then raise exception 'A11 FAILED: own-business lead insert did not persist'; end if;
  if v_deal <> 1 then raise exception 'A11 FAILED: own-business deal insert did not persist'; end if;
  raise notice 'OK  A11 legitimate in-tenant inserts still persist';
end
$a11$;

-- ============================================================
-- A12. No permissive catch-all policy remains on the CRM tables.
-- A single WITH CHECK (true) policy re-opens everything above.
-- ============================================================
do $a12$
declare
  v_bad text;
begin
  select string_agg(tablename || '.' || policyname, ', ')
    into v_bad
    from pg_policies
   where schemaname = 'public'
     and tablename in ('deals', 'contacts', 'leads')
     and (coalesce(with_check, '') in ('true', '(true)')
          or coalesce(qual, '') in ('true', '(true)'));
  if v_bad is not null then
    raise exception 'A12 FAILED: permissive catch-all policy still present: %', v_bad;
  end if;
  raise notice 'OK  A12 no permissive catch-all policy on deals/contacts/leads';
end
$a12$;

\echo ''
\echo 'CRM tenant + ownership acceptance: ALL ASSERTIONS PASSED'
