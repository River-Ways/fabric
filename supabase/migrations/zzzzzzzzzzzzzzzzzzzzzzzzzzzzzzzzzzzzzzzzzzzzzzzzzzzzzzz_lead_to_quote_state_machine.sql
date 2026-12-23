-- Lead → quote journey: four defects closed after driving the journey, not reading it.
--
-- WHY THIS FILE SORTS LAST
-- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` injects
-- `PERFORM public.assert_business_access(p_business_id)` into EVERY security
-- definer function whose body takes `p_business_id`. That rule is right for
-- tenant data and wrong for a public intake: `submit_public_lead` is the
-- anonymous form's only write path, and the injected guard refused every
-- signed-in visitor who is not a member of the business being enquired at
-- (measured: 42501 NOT_AUTHORIZED). So the intake is re-declared here, after
-- every injector, and a regression assertion in
-- tests/database/48_lead_to_quote_acceptance_journey.sql fails if the guard
-- ever comes back.
--
-- D1  submit_public_lead refused signed-in non-member visitors.
--     A visitor with no session worked; a visitor who happens to be signed in
--     to another business was refused. The form is public, so identity must not
--     change whether a stranger may leave their details.
-- D2  transition_demand validated the status VOCABULARY but not the TRANSITION.
--     Measured on the shipped chain: draft → accepted returned true, so an
--     operator could record a customer acceptance that never happened; and
--     accepted → sent returned true, erasing a real acceptance. Both produced
--     persisted rows that misstate a business fact.
-- D3  A second, weaker transition_demand overload (3-arg) existed and was
--     granted to PUBLIC. It validated nothing, wrote no activity trail, and
--     skipped every timestamp side-effect. One rule must have one
--     implementation, so it now delegates to the validated signature.
-- D4  respond_to_quote recorded the customer's decision nowhere in the
--     append-only trail. The only evidence was a notification row, which the
--     user can delete. The acceptance is now written to demand_activity with a
--     NULL actor, which is what "the customer, via the share token" means.

-- ---------------------------------------------------------------------------
-- D1. The public intake accepts any visitor; the business is the scope.
-- ---------------------------------------------------------------------------
create or replace function public.submit_public_lead(
  p_business_id   uuid,
  p_full_name     text,
  p_email         text,
  p_phone         text default null,
  p_company_name  text default null,
  p_message       text default null,
  p_interested_in text default null,
  p_source        text default null
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_id uuid;
  v_existing uuid;
begin
  -- Deliberately NO membership check. This function exists so that a stranger
  -- can leave their details; requiring membership would refuse exactly the
  -- callers it is for. The caller cannot choose status, assignment or any
  -- timestamp, so the most it can do is append an unassigned `new` lead to the
  -- business whose page it is looking at — the same thing an anonymous visitor
  -- can already do.
  if p_business_id is null then
    raise exception 'a business is required' using errcode = '22023';
  end if;
  if not exists (select 1 from public.businesses b where b.id = p_business_id) then
    raise exception 'unknown business' using errcode = '22023';
  end if;
  if coalesce(btrim(p_full_name), '') = '' or coalesce(btrim(p_email), '') = '' then
    raise exception 'name and email are required' using errcode = '22023';
  end if;
  if length(btrim(p_full_name)) > 200 or length(btrim(p_email)) > 320
     or length(coalesce(p_message, '')) > 4000 then
    raise exception 'submission too long' using errcode = '22023';
  end if;
  if btrim(p_email) !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid email' using errcode = '22023';
  end if;

  -- Repeat submits (a visitor double-clicking, or retrying after a timeout)
  -- return the same lead instead of stacking duplicates in the pipeline.
  select l.id into v_existing
  from public.leads l
  where l.business_id = p_business_id
    and lower(l.email) = lower(btrim(p_email))
    and l.created_at > now() - interval '2 minutes'
  order by l.created_at desc
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  insert into public.leads (
    business_id, full_name, email, phone, company_name, message, interested_in,
    source, referrer, status, assigned_to, contacted_at, converted_at, created_at
  ) values (
    p_business_id, btrim(p_full_name), btrim(p_email), nullif(btrim(p_phone), ''),
    nullif(btrim(p_company_name), ''), nullif(btrim(p_message), ''),
    nullif(btrim(p_interested_in), ''), coalesce(nullif(btrim(p_source), ''), 'website'),
    null, 'new', null, null, null, now()
  )
  returning id into v_id;

  return v_id;
end
$fn$;

revoke all on function public.submit_public_lead(uuid, text, text, text, text, text, text, text) from public;
grant execute on function public.submit_public_lead(uuid, text, text, text, text, text, text, text)
  to anon, authenticated;

-- ---------------------------------------------------------------------------
-- D2. transition_demand becomes a state machine, not a status setter.
--
-- The map is the operator's authority: every move below is one a person is
-- allowed to make on the record. The customer's own decision states remain
-- reachable by the operator because a phone call is still a decision — but the
-- demand_activity row records WHO made it, which is the difference between a
-- customer acceptance and an operator's note of one.
--
-- A refused move returns false and touches nothing, which is the contract the
-- action centre already handles.
-- ---------------------------------------------------------------------------
create or replace function public.transition_demand(
  p_entity text,
  p_entity_id uuid,
  p_to_status text,
  p_lost_reason text default null
) returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_business uuid;
  v_lead uuid;
  v_actor uuid;
  v_from text;
  v_allowed text[];
begin
  if p_entity = 'request' then
    select r.business_id, r.lead_id, r.status into v_business, v_lead, v_from
    from public.lead_requests r where r.id = p_entity_id;
  elsif p_entity = 'quote' then
    select q.business_id, q.lead_id, q.status into v_business, v_lead, v_from
    from public.quotes q where q.id = p_entity_id;
  elsif p_entity = 'order' then
    select o.business_id, o.lead_id, o.status into v_business, v_lead, v_from
    from public.sales_orders o where o.id = p_entity_id;
  else
    raise exception 'invalid entity';
  end if;

  if v_business is null then
    return false;
  end if;
  if not exists (select 1 from public.get_current_staff() cs where cs.business_id = v_business) then
    raise exception 'not a member';
  end if;

  if p_entity = 'request' then
    if p_to_status !~ '^(new|reviewing|qualified|quoted|accepted|fulfilled|rejected|abandoned)$' then
      raise exception 'invalid status';
    end if;
    v_allowed := case v_from
      when 'new'       then array['reviewing','qualified','rejected','abandoned']
      when 'reviewing' then array['qualified','quoted','rejected','abandoned']
      when 'qualified' then array['quoted','accepted','rejected','abandoned']
      when 'quoted'    then array['accepted','rejected','abandoned']
      when 'accepted'  then array['fulfilled']
      when 'rejected'  then array['reviewing']
      when 'abandoned' then array['reviewing']
      else array[]::text[]
    end;
  elsif p_entity = 'quote' then
    if p_to_status !~ '^(draft|sent|viewed|accepted|rejected|expired|converted)$' then
      raise exception 'invalid status';
    end if;
    v_allowed := case v_from
      when 'draft'    then array['sent','expired','rejected']
      when 'sent'     then array['viewed','accepted','rejected','expired']
      when 'viewed'   then array['accepted','rejected','expired']
      when 'accepted' then array['converted']
      when 'expired'  then array['sent']
      else array[]::text[]
    end;
  else
    if p_to_status !~ '^(confirmed|in_fulfilment|fulfilled|completed|cancelled)$' then
      raise exception 'invalid status';
    end if;
    v_allowed := case v_from
      when 'confirmed'     then array['in_fulfilment','cancelled']
      when 'in_fulfilment' then array['fulfilled','cancelled']
      when 'fulfilled'     then array['completed']
      else array[]::text[]
    end;
  end if;

  if not (p_to_status = any (v_allowed)) then
    return false;
  end if;

  -- The actor is the caller's staff row IN THIS BUSINESS. `limit 1` across all
  -- of a user's staff rows would attribute the move to the wrong tenant once
  -- someone belongs to more than one business.
  select s.id into v_actor
  from public.staff s
  where s.user_id = auth.uid() and s.business_id = v_business
  limit 1;

  if p_entity = 'request' then
    update public.lead_requests
       set status = p_to_status,
           lost_reason = coalesce(p_lost_reason, lost_reason),
           updated_at = now()
     where id = p_entity_id;
  elsif p_entity = 'quote' then
    update public.quotes
       set status = p_to_status, updated_at = now()
     where id = p_entity_id;
  else
    update public.sales_orders
       set status = p_to_status,
           fulfilled_at = case when p_to_status = 'fulfilled' then now() else fulfilled_at end,
           completed_at = case when p_to_status = 'completed' then now() else completed_at end,
           cancelled_at = case when p_to_status = 'cancelled' then now() else cancelled_at end,
           cancel_reason = coalesce(p_lost_reason, cancel_reason)
     where id = p_entity_id;
  end if;

  insert into public.demand_activity (business_id, lead_id, actor_staff_id, action, entity_type, entity_id, details)
  values (v_business, v_lead, v_actor, p_entity || '.status_change', p_entity, p_entity_id,
          jsonb_build_object('from_status', v_from, 'to_status', p_to_status, 'lost_reason', p_lost_reason));
  return true;
end
$fn$;

revoke all on function public.transition_demand(text, uuid, text, text) from public, anon;
grant execute on function public.transition_demand(text, uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- D3. The legacy overload keeps working for any caller that still uses it, but
-- it no longer has its own semantics: it delegates to the validated signature.
-- ---------------------------------------------------------------------------
create or replace function public.transition_demand(
  p_entity_id uuid,
  p_entity_type text,
  p_new_status text
) returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  return public.transition_demand(p_entity_type, p_entity_id, p_new_status, null);
end
$fn$;

revoke all on function public.transition_demand(uuid, text, text) from public, anon;
grant execute on function public.transition_demand(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- D4. The customer's decision lands in the append-only trail.
-- ---------------------------------------------------------------------------
create or replace function public.respond_to_quote(
  p_token text,
  p_accept boolean
) returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  q public.quotes%rowtype;
begin
  if p_token is null or length(btrim(p_token)) < 32 then
    return false;
  end if;

  select * into q
  from public.quotes
  where access_token = p_token
    and (expires_at is null or expires_at > now())
  for update;

  if not found or q.status = 'draft' then
    return false;
  end if;
  if q.status in ('accepted', 'rejected', 'converted', 'expired') then
    return false;
  end if;
  if q.status not in ('sent', 'viewed') then
    return false;
  end if;
  if q.valid_until is not null and q.valid_until <= now() then
    return false;
  end if;

  update public.quotes
     set status = case when p_accept then 'accepted' else 'rejected' end,
         updated_at = now()
   where id = q.id and status in ('sent', 'viewed');

  if not found then
    return false;
  end if;

  if p_accept and q.request_id is not null then
    update public.lead_requests
       set status = 'accepted', updated_at = now()
     where id = q.request_id and business_id = q.business_id;
  end if;

  -- actor_staff_id stays NULL: the decision was made by the customer through
  -- the share token, not by a member of staff. That NULL is the audit fact.
  insert into public.demand_activity (business_id, lead_id, actor_staff_id, action, entity_type, entity_id, details)
  values (q.business_id, q.lead_id, null,
          case when p_accept then 'quote.accepted' else 'quote.rejected' end,
          'quote', q.id,
          jsonb_build_object('via', 'portal_token', 'from_status', q.status));

  return true;
end
$fn$;

revoke all on function public.respond_to_quote(text, boolean) from public;
grant execute on function public.respond_to_quote(text, boolean) to anon, authenticated;

notify pgrst, 'reload schema';

-- ---------------------------------------------------------------------------
-- D5. An assignment nobody is told about is not an assignment.
--
-- Measured on the shipped chain: assigning a lead wrote the column and created
-- zero notifications for the assignee, so a salesperson had to discover the
-- work by browsing. The notification is best-effort — a notification failure
-- must never block the assignment (the same contract demand_notify keeps).
-- ---------------------------------------------------------------------------
create or replace function public.notify_lead_assignment() returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  if new.assigned_to is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.assigned_to is not distinct from old.assigned_to then
    return new;
  end if;

  begin
    insert into public.notifications (business_id, user_id, type, category, title, message,
                                      entity_type, entity_id, action_url, priority)
    select new.business_id, s.user_id, 'lead', 'task',
           'Lead assigned to you: ' || coalesce(nullif(new.full_name, ''), 'a new lead'),
           coalesce(new.source, 'website') || ' · ' || coalesce(new.email, 'no email')
             || coalesce(' · ' || nullif(new.company_name, ''), ''),
           'leads', new.id, '/app/leads', 'normal'
    from public.staff s
    where s.id = new.assigned_to
      and s.user_id is not null
    on conflict do nothing;
  exception when others then
    null;
  end;

  return new;
end
$fn$;

drop trigger if exists trg_notify_lead_assignment on public.leads;
create trigger trg_notify_lead_assignment
  after insert or update of assigned_to on public.leads
  for each row execute function public.notify_lead_assignment();
