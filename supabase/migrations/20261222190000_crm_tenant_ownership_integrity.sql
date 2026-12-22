-- CRM tenant integrity and ownership authority.
--
-- WHY THIS EXISTS
-- An external review of a candidate CRM foundation raised three blocking
-- classes: ownership reassigned outside the authorization rules, a definer
-- function acting on another tenant's lead, and public intake able to distort
-- response measurements. That patch is not in this repository, so its exact
-- findings cannot be corrected here. The classes it named are present in the
-- shipped CRM, which is what this migration closes:
--
--   1. SAME-BUSINESS REFERENCES. deals.owner_id -> staff(id), deals.contact_id
--      -> contacts(id), contacts.lead_id -> leads(id) and leads.assigned_to ->
--      staff(id) were plain foreign keys with no tenant predicate, and every
--      CRM policy checks membership only. A member of business A could point a
--      record at staff, contacts or leads belonging to business B. Reproduced
--      on a fresh chain: a deal persisted with another tenant's owner.
--   2. OWNERSHIP AUTHORITY. Nothing defined who may hand a record to someone
--      else, so any member could reassign any deal or lead.
--   3. LEAD INSERT SCOPE. leads had `leads_public_insert` WITH CHECK (true) for
--      anon AND authenticated, so any signed-in user of any business could
--      insert a lead into any other business with any status or timestamp.
--      (anon holds no INSERT grant, so the policy was inert for anonymous
--      callers; the authenticated hole was live.)
--
-- The guards are triggers, not policies, on purpose: RLS does not apply to
-- SECURITY DEFINER bodies, and these columns are written by definer functions
-- (offboard_staff reassigns ownership). A policy-only fix would protect the
-- browser and leave the server-side path open.
--
-- Internal writers (cron, event bus, edge functions running as service role)
-- carry no JWT. They are authorized by design, matching
-- zzzzzzzz_internal_writer_reachability_guards.sql; a browser session must
-- still prove membership and authority.
--
-- Verified by tests/database/46_crm_tenant_ownership_acceptance.sql, which
-- fails on the pre-fix schema (A1: a cross-tenant owner persisted) and passes
-- after it, with positive controls so a guard that blocks everything cannot
-- pass.

-- ---------------------------------------------------------------- 1. references
create or replace function public.crm_assert_same_business_refs()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_other uuid;
begin
  if tg_table_name = 'deals' then
    if new.owner_id is not null then
      select s.business_id into v_other from public.staff s where s.id = new.owner_id;
      if v_other is distinct from new.business_id then
        raise exception 'deal owner % does not belong to this business', new.owner_id
          using errcode = '42501';
      end if;
    end if;
    if new.contact_id is not null then
      select c.business_id into v_other from public.contacts c where c.id = new.contact_id;
      if v_other is distinct from new.business_id then
        raise exception 'deal contact % belongs to another business', new.contact_id
          using errcode = '42501';
      end if;
    end if;
  elsif tg_table_name = 'contacts' then
    if new.lead_id is not null then
      select l.business_id into v_other from public.leads l where l.id = new.lead_id;
      if v_other is distinct from new.business_id then
        raise exception 'contact lead % belongs to another business', new.lead_id
          using errcode = '42501';
      end if;
    end if;
  elsif tg_table_name = 'leads' then
    if new.assigned_to is not null then
      select s.business_id into v_other from public.staff s where s.id = new.assigned_to;
      if v_other is distinct from new.business_id then
        raise exception 'lead assignee % does not belong to this business', new.assigned_to
          using errcode = '42501';
      end if;
    end if;
  end if;
  return new;
end
$fn$;

drop trigger if exists crm_same_business_refs on public.deals;
create trigger crm_same_business_refs before insert or update on public.deals
  for each row execute function public.crm_assert_same_business_refs();

drop trigger if exists crm_same_business_refs on public.contacts;
create trigger crm_same_business_refs before insert or update on public.contacts
  for each row execute function public.crm_assert_same_business_refs();

drop trigger if exists crm_same_business_refs on public.leads;
create trigger crm_same_business_refs before insert or update on public.leads
  for each row execute function public.crm_assert_same_business_refs();

-- ---------------------------------------------------------------- 2. authority
-- Who may hand a record to another person: an owner, admin or manager of the
-- record's business. Taking a record yourself, or releasing it, needs no
-- authority beyond membership -- those are the ordinary ways work moves.
create or replace function public.crm_assert_ownership_authority()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_actor uuid;
  v_role text;
  v_target uuid;
  v_uid uuid := auth.uid();
begin
  if tg_table_name = 'deals' then
    if tg_op = 'UPDATE' and new.owner_id is not distinct from old.owner_id then
      return new;
    end if;
    v_target := new.owner_id;
  else
    if tg_op = 'UPDATE' and new.assigned_to is not distinct from old.assigned_to then
      return new;
    end if;
    v_target := new.assigned_to;
  end if;

  -- A release, or taking the record yourself, is ordinary work.
  if v_target is null then
    return new;
  end if;

  select cs.id, cs.role into v_actor, v_role
    from public.get_current_staff() cs
   where cs.business_id = new.business_id
   limit 1;

  if v_actor is null then
    -- No staff row for this business. A server-side session has no JWT and is
    -- authorized by design; a browser session must not reach here at all.
    if v_uid is null then
      return new;
    end if;
    raise exception 'not a member of this business' using errcode = '42501';
  end if;

  if v_target = v_actor then
    return new;
  end if;
  if v_role in ('owner', 'admin', 'manager') then
    return new;
  end if;

  raise exception 'only an owner, admin or manager can assign this record to another person'
    using errcode = '42501';
end
$fn$;

drop trigger if exists crm_ownership_authority on public.deals;
create trigger crm_ownership_authority before insert or update on public.deals
  for each row execute function public.crm_assert_ownership_authority();

drop trigger if exists crm_ownership_authority on public.leads;
create trigger crm_ownership_authority before insert or update on public.leads
  for each row execute function public.crm_assert_ownership_authority();

-- ---------------------------------------------------------------- 3. lead insert
-- The only product path that creates a lead is the signed-in Leads page. The
-- permissive policy had no counterpart in the client and no grant for anon, so
-- it only ever authorized cross-tenant writes. A future public intake form must
-- go through a dedicated RPC that forces server-side timestamps and status,
-- not through a table policy.
drop policy if exists leads_public_insert on public.leads;
drop policy if exists leads_business_insert on public.leads;
create policy leads_business_insert on public.leads
  for insert to authenticated
  with check (business_id in (select cs.business_id from public.get_current_staff() cs));

-- ---------------------------------------------------------------- 4. defence in depth
-- create_lead_request verified membership of the lead's business, then updated
-- the lead by id alone. Safe today, and it proves nothing: the update must name
-- the business it was authorized for.

CREATE OR REPLACE FUNCTION public.create_lead_request(p_lead_id uuid, p_request_type text, p_title text, p_description text DEFAULT NULL::text, p_product_id uuid DEFAULT NULL::uuid, p_quantity numeric DEFAULT NULL::numeric, p_location text DEFAULT NULL::text, p_budget numeric DEFAULT NULL::numeric, p_urgency text DEFAULT 'normal'::text, p_attachments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_business UUID; v_contact UUID; v_assignee UUID; v_id UUID; v_num INT;
  v_lead leads%ROWTYPE;
BEGIN
  IF p_request_type !~ '^(product|service|inspection|consultation|callback|custom)$' THEN
    RAISE EXCEPTION 'invalid request type: %', p_request_type;
  END IF;
  SELECT * INTO v_lead FROM leads WHERE id = p_lead_id;
  IF v_lead.id IS NULL THEN RAISE EXCEPTION 'lead not found'; END IF;
  v_business := v_lead.business_id;
  v_assignee := COALESCE(v_lead.assigned_to, (SELECT id FROM staff WHERE user_id = auth.uid() LIMIT 1));
  v_contact := (SELECT c.id FROM contacts c WHERE c.lead_id = p_lead_id LIMIT 1);
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_business) THEN
    RAISE EXCEPTION 'not a member';
  END IF;
  INSERT INTO lead_requests (business_id, lead_id, contact_id, request_type, title, description,
                             product_id, quantity, location, budget, urgency, assigned_to, attachments)
  VALUES (v_business, p_lead_id, v_contact, p_request_type, p_title, p_description,
          p_product_id, p_quantity, p_location, p_budget, p_urgency, v_assignee, p_attachments)
  RETURNING id, request_number INTO v_id, v_num;
  -- advance the lead funnel (contacted → qualified bends backward-safe)
  IF EXISTS (SELECT 1 FROM leads WHERE id = p_lead_id AND status = 'new') THEN
    UPDATE leads SET status = 'contacted', contacted_at = NOW()
     WHERE id = p_lead_id AND business_id = v_business;
  END IF;
  INSERT INTO demand_activity (business_id, lead_id, actor_staff_id, action, entity_type, entity_id, details)
  VALUES (v_business, p_lead_id, v_assignee, 'request.created', 'request', v_id,
          jsonb_build_object('request_type', p_request_type, 'request_number', v_num, 'title', p_title));
  RETURN v_id;
END;
$function$
