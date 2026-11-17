-- Core module workflow closure (Increment 2).
--
-- Two reachable customer actions could not complete:
--
-- 1. CRM: `mineOnly` defaults to true for sales roles (staff/team_lead) and
--    filters on `d.assignee_id === staff.id || d.owner_id === staff.id`.
--    `deals` has NO assignee_id column, nothing populated owner_id, and
--    CRM.tsx's addDeal never sent it. A salesperson therefore created a deal
--    and it immediately vanished from their own default view.
--
-- 2. Finance: `bank_accounts.account_id` is NOT NULL and FK -> accounts(id),
--    and `bank_accounts.name` is NOT NULL. FinanceCenter's add-account form
--    collects neither (and has no GL picker), so adding a bank account always
--    failed with 'null value in column "account_id"'.
--
-- Both are closed server-side so the guarantee holds for every caller rather
-- than only the two pages that were patched.

-- ---------------------------------------------------------------------------
-- 1. Deals: default owner_id to the creating member.
-- ---------------------------------------------------------------------------
create or replace function public.bridge_deal_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_staff_id uuid;
begin
  -- deals.owner_id has a foreign key to the GLOBAL staff table, so the
  -- database alone would accept a staff row from an unrelated business.
  -- Reject that here: an owner must be a member of THIS deal's business.
  if new.owner_id is not null then
    if not exists (
      select 1 from public.staff s
       where s.id = new.owner_id
         and s.business_id = new.business_id
    ) then
      raise exception 'Deal owner must belong to the deal business.'
        using errcode = '42501';
    end if;
  elsif tg_op = 'INSERT' then
    -- Resolve the member of THIS deal's business. A user may belong to more
    -- than one business (subsidiaries), so never take an arbitrary row.
    select cs.id into v_staff_id
      from public.get_current_staff() cs
     where cs.business_id = new.business_id
     limit 1;
    if v_staff_id is not null then
      new.owner_id := v_staff_id;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists bridge_deal_owner_trg on public.deals;
create trigger bridge_deal_owner_trg
  before insert or update of owner_id, business_id on public.deals
  for each row
  execute function public.bridge_deal_owner();

revoke all on function public.bridge_deal_owner() from public, anon;

-- ---------------------------------------------------------------------------
-- 2. Chart of accounts: idempotently ensure a default cash/bank account.
--    Returns the id of the business's cash account.
-- ---------------------------------------------------------------------------
create or replace function public.ensure_default_chart_of_accounts(p_business_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_account_id uuid;
  v_staff_id uuid;
begin
  if p_business_id is null then
    raise exception 'business_id is required';
  end if;

  -- Chart-of-accounts creation changes financial configuration. Membership
  -- alone is insufficient: only business owners and admins may mutate it.
  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
    RAISE EXCEPTION 'Unauthorized: owner or admin role required' USING ERRCODE = '42501';
  END IF;

  -- Keep the tenant guard inline so re-applying this migration cannot strip it.
  perform public.assert_business_access(p_business_id);

  select cs.id into v_staff_id
    from public.get_current_staff() cs
   where cs.business_id = p_business_id
   limit 1;

  if v_staff_id is null then
    raise exception 'Not a member of this business' using errcode = '42501';
  end if;

  select a.id into v_account_id
    from public.accounts a
   where a.business_id = p_business_id
     and a.is_cash is true
   order by a.code
   limit 1;

  if v_account_id is not null then
    return v_account_id;
  end if;

  -- Reuse an existing 1010 by code before inserting, so a business that already
  -- charted its accounts is never given a duplicate.
  select a.id into v_account_id
    from public.accounts a
   where a.business_id = p_business_id
     and a.code = '1010'
   limit 1;

  if v_account_id is not null then
    update public.accounts
       set is_cash = true,
           updated_at = now()
     where id = v_account_id
       and coalesce(is_cash, false) is not true;
    return v_account_id;
  end if;

  insert into public.accounts (business_id, code, name, type, is_cash, is_active)
  values (p_business_id, '1010', 'Cash at Bank', 'asset', true, true)
  on conflict (business_id, code) do update
    set is_cash = true,
        updated_at = now()
  returning id into v_account_id;

  return v_account_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Bank accounts: create one with its required GL account.
-- ---------------------------------------------------------------------------
create or replace function public.create_bank_account(
  p_business_id uuid,
  p_account_name text,
  p_bank_name text default null,
  p_account_number text default null,
  p_account_type text default 'current',
  p_balance numeric default 0
)
returns public.bank_accounts
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_staff_id uuid;
  v_account_id uuid;
  v_row public.bank_accounts;
begin
  if p_business_id is null then
    raise exception 'business_id is required';
  end if;
  if coalesce(btrim(p_account_name), '') = '' then
    raise exception 'Account name is required';
  end if;

  -- This SECURITY DEFINER RPC bypasses table RLS, so enforce the finance
  -- administration role explicitly at the function boundary.
  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
    RAISE EXCEPTION 'Unauthorized: owner or admin role required' USING ERRCODE = '42501';
  END IF;

  perform public.assert_business_access(p_business_id);

  select cs.id into v_staff_id
    from public.get_current_staff() cs
   where cs.business_id = p_business_id
   limit 1;

  if v_staff_id is null then
    raise exception 'Not a member of this business' using errcode = '42501';
  end if;

  v_account_id := public.ensure_default_chart_of_accounts(p_business_id);

  insert into public.bank_accounts (
    business_id, account_id, name, account_name,
    bank_name, account_number, account_type, balance, is_active
  )
  values (
    p_business_id, v_account_id, btrim(p_account_name), btrim(p_account_name),
    nullif(btrim(coalesce(p_bank_name, '')), ''),
    nullif(btrim(coalesce(p_account_number, '')), ''),
    coalesce(nullif(btrim(coalesce(p_account_type, '')), ''), 'current'),
    coalesce(p_balance, 0),
    true
  )
  returning * into v_row;

  return v_row;
end;
$$;

revoke all on function public.ensure_default_chart_of_accounts(uuid) from public, anon;
revoke all on function public.create_bank_account(uuid, text, text, text, text, numeric) from public, anon;
grant execute on function public.ensure_default_chart_of_accounts(uuid) to authenticated, service_role;
grant execute on function public.create_bank_account(uuid, text, text, text, text, numeric) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4. Tasks: keep project_id inside the task's own business.
--    tasks.project_id has no foreign key, so a direct API caller could point a
--    task at another business's project. The UI only offers same-business
--    projects; this makes the guarantee hold for every caller.
-- ---------------------------------------------------------------------------
create or replace function public.bridge_task_project()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.project_id is not null then
    if not exists (
      select 1 from public.projects p
       where p.id = new.project_id
         and p.business_id = new.business_id
    ) then
      new.project_id := null;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists bridge_task_project_trg on public.tasks;
create trigger bridge_task_project_trg
  before insert or update of project_id, business_id on public.tasks
  for each row
  execute function public.bridge_task_project();

revoke all on function public.bridge_task_project() from public, anon;
