-- ============================================================================
-- AVZ-26 A6: FINANCIAL POSTING PATH — STAFF IDENTITY RESOLUTION
-- ============================================================================
-- Root cause (one class, three call sites): `public.get_current_staff()` was
-- hardened to RETURNS TABLE(id uuid, business_id uuid, role text) in
-- 20260924230200 / 20261008202000. Three financial posting functions still
-- treat it as the OLD scalar-returning form, or confuse `auth.uid()` (the
-- auth.users id) with `staff.id` (the staff row id). All three abort at
-- runtime, so the entire invoice-to-journal write path is dead:
--
--   avenize_post_invoice_to_ledger   v_staff_id := public.get_current_staff()
--       -> "invalid input syntax for type uuid: (uuid,uuid,role)"
--   avenize_post_journal_entry       (select user_id from get_current_staff())
--       -> "column \"user_id\" does not exist"
--   create_journal_entry_with_lines  posted_by = auth.uid()
--       -> FK violation: journal_entries_posted_by_fkey references staff(id),
--          and auth.uid() is an auth.users id, not a staff id
--   avenize_post_invoice_to_ledger   v_invoice.issued_at referenced
--       -> "record \"v_invoice\" has no field \"issued_at\"" (column absent)
--   avenize_post_journal_entry       entry_number never populated
--       -> "null value in column \"entry_number\" violates not-null
--          constraint" (no column default, no trigger)
--
-- None of these were caught by the migration chain (plpgsql resolves the
-- field at execution time) or by the existing suites (which asserted grants
-- and function existence, never a real posting). Achievement 2's ledger suite
-- is the coverage that makes this class detectable.
--
-- The identity resolution is now `select id from public.get_current_staff()`,
-- which is the staff row for auth.uid() and is the value journal_entries
-- .posted_by requires. Fail-closed behaviour is preserved and made explicit:
-- a caller with no staff row raises before any write.
--
-- Grants, SECURITY attribute and search_path are re-asserted exactly as the
-- canonical definitions had them. Idempotent: CREATE OR REPLACE only.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. avenize_post_journal_entry — the low-level posting primitive
-- ----------------------------------------------------------------------------
create or replace function public.avenize_post_journal_entry(
  p_business_id uuid,
  p_entry_date date,
  p_description text,
  p_lines jsonb,
  p_reference text default null,
  p_source_type text default null,
  p_source_id uuid default null,
  p_currency text default 'NGN',
  p_idempotency_key text default null
) returns uuid language plpgsql security invoker set search_path = public, extensions, pg_temp as $$
declare
  v_id uuid;
  v_total_debit numeric := 0;
  v_total_credit numeric := 0;
  v_account uuid;
  v_debit numeric;
  v_credit numeric;
  v_period_status text;
  v_posted_by uuid;
  v_entry_number text;
  v_source_type text := coalesce(nullif(btrim(p_source_type), ''), 'avenize_post_journal_entry');
  v_reference text := coalesce(nullif(btrim(p_idempotency_key), ''), nullif(btrim(p_reference), ''));
begin
  -- Resolve the caller's STAFF row id. journal_entries.posted_by is a FK to
  -- staff(id), so auth.uid() (an auth.users id) can never be used here.
  select s.id into v_posted_by from public.get_current_staff() s where s.business_id = p_business_id limit 1;
  if v_posted_by is null then raise exception 'Business access denied'; end if;
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) < 2 then raise exception 'At least two journal lines are required'; end if;
  select status into v_period_status from public.avenize_fiscal_periods where business_id = p_business_id and p_entry_date between period_start and period_end order by period_start desc limit 1;
  if v_period_status = 'closed' then raise exception 'Fiscal period is closed'; end if;
  if v_reference is not null then
    select id into v_id from public.journal_entries where business_id = p_business_id and source_type = v_source_type and reference = v_reference limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  for v_account,v_debit,v_credit in select (x->>'account_id')::uuid,coalesce((x->>'debit')::numeric,0),coalesce((x->>'credit')::numeric,0) from jsonb_array_elements(p_lines) x loop
    if v_debit < 0 or v_credit < 0 or (v_debit = 0 and v_credit = 0) or (v_debit > 0 and v_credit > 0) then raise exception 'Invalid journal line'; end if;
    if not exists (select 1 from public.accounts where id = v_account and business_id = p_business_id and coalesce(is_active,true)) then raise exception 'Account does not belong to business'; end if;
    v_total_debit := v_total_debit + v_debit; v_total_credit := v_total_credit + v_credit;
  end loop;
  if v_total_debit <= 0 or v_total_debit <> v_total_credit then raise exception 'Journal is not balanced'; end if;
  -- journal_entries.entry_number is NOT NULL with no column default, and no
  -- trigger populates it: the primitive must generate it. The timestamp +
  -- random-suffix scheme is collision-safe under concurrency, unlike a
  -- MAX(entry_number)+1 counter, and matches create_journal_entry_with_lines.
  v_entry_number := 'JE-' || to_char(clock_timestamp(),'YYYYMMDDHH24MISSMS') || '-' || substr(gen_random_uuid()::text,1,8);
  insert into public.journal_entries(business_id,entry_number,date,description,status,posted_by,posted_at,reference,source_type,source_id,currency)
  values(p_business_id,v_entry_number,p_entry_date,p_description,'posted',v_posted_by,now(),v_reference,v_source_type,p_source_id,p_currency)
  returning id into v_id;
  insert into public.journal_lines(business_id,journal_entry_id,account_id,debit,credit,description,currency)
  select p_business_id,v_id,(x->>'account_id')::uuid,coalesce((x->>'debit')::numeric,0),coalesce((x->>'credit')::numeric,0),coalesce(x->>'description',p_description),p_currency
  from jsonb_array_elements(p_lines) x;
  return v_id;
exception when unique_violation then
  if v_reference is not null then
    select id into v_id from public.journal_entries where business_id = p_business_id and source_type = v_source_type and reference = v_reference limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  raise;
end;$$;

revoke execute on function public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) from public,anon;
grant execute on function public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) to authenticated;

-- ----------------------------------------------------------------------------
-- 2. avenize_post_invoice_to_ledger — invoice -> journal
-- ----------------------------------------------------------------------------
create or replace function public.avenize_post_invoice_to_ledger(
  p_business_id uuid,
  p_invoice_id uuid,
  p_receivable_account_id uuid,
  p_revenue_account_id uuid,
  p_tax_account_id uuid default null,
  p_wht_account_id uuid default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_invoice public.invoices%rowtype;
  v_staff_id uuid;
  v_journal_id uuid;
  v_lines jsonb := '[]'::jsonb;
  v_key text;
begin
  -- Staff row id (NOT the auth user id, NOT the whole get_current_staff row).
  select s.id into v_staff_id from public.get_current_staff() s where s.business_id = p_business_id limit 1;
  if v_staff_id is null then
    raise exception 'Authenticated staff context required';
  end if;

  select * into v_invoice
  from public.invoices
  where id = p_invoice_id
    and business_id = p_business_id
  for update;

  if not found then
    raise exception 'Invoice not found for business';
  end if;

  if coalesce(v_invoice.total, 0) <= 0 then
    raise exception 'Invoice total must be greater than zero';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    v_key := 'invoice:' || p_invoice_id::text;
  else
    v_key := p_idempotency_key;
  end if;

  if not exists (select 1 from public.accounts where id=p_receivable_account_id and business_id=p_business_id) then
    raise exception 'Receivable account is outside business';
  end if;
  if not exists (select 1 from public.accounts where id=p_revenue_account_id and business_id=p_business_id) then
    raise exception 'Revenue account is outside business';
  end if;
  if coalesce(v_invoice.vat_amount, 0) > 0 then
    if p_tax_account_id is null then raise exception 'Tax account required for taxable invoice'; end if;
    if not exists (select 1 from public.accounts where id=p_tax_account_id and business_id=p_business_id) then raise exception 'Tax account is outside business'; end if;
  end if;
  if coalesce(v_invoice.wht_amount, 0) > 0 then
    if p_wht_account_id is null then raise exception 'WHT account required for WHT invoice'; end if;
    if not exists (select 1 from public.accounts where id=p_wht_account_id and business_id=p_business_id) then raise exception 'WHT account is outside business'; end if;
  end if;

  v_lines := jsonb_build_array(
    jsonb_build_object('account_id', p_receivable_account_id, 'debit', greatest(coalesce(v_invoice.total,0),0), 'credit', 0, 'description', 'Accounts receivable'),
    jsonb_build_object('account_id', p_revenue_account_id, 'debit', 0, 'credit', greatest(coalesce(v_invoice.subtotal,0),0), 'description', 'Revenue')
  );
  if coalesce(v_invoice.vat_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_array(jsonb_build_object('account_id', p_tax_account_id, 'debit', 0, 'credit', v_invoice.vat_amount, 'description', 'VAT payable'));
  end if;
  if coalesce(v_invoice.wht_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_array(jsonb_build_object('account_id', p_wht_account_id, 'debit', v_invoice.wht_amount, 'credit', 0, 'description', 'WHT receivable'));
  end if;

  v_journal_id := public.avenize_post_journal_entry(
    p_business_id,
    -- invoices has issue_date; there is no issued_at column (referencing one
    -- raises "record v_invoice has no field issued_at" at execution time).
    coalesce(v_invoice.issue_date, current_date),
    'Invoice ' || coalesce(v_invoice.invoice_number, v_invoice.id::text),
    v_lines,
    coalesce(v_invoice.invoice_number, v_invoice.id::text),
    'invoice',
    v_invoice.id,
    coalesce(v_invoice.currency, 'NGN'),
    v_key
  );
  return v_journal_id;
end;
$$;

revoke all on function public.avenize_post_invoice_to_ledger(uuid,uuid,uuid,uuid,uuid,uuid,text) from public, anon;
grant execute on function public.avenize_post_invoice_to_ledger(uuid,uuid,uuid,uuid,uuid,uuid,text) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. create_journal_entry_with_lines — the manual entry path Accounting.tsx uses
-- ----------------------------------------------------------------------------
create or replace function public.create_journal_entry_with_lines(p_business_id uuid,p_date date,p_reference text,p_description text,p_currency text,p_lines jsonb) returns uuid language plpgsql security definer set search_path=public as $$
declare v_entry_id uuid;v_entry_number text;v_debit numeric:=0;v_credit numeric:=0;v_line jsonb;v_account_id uuid;v_posted_by uuid;
begin
 if not exists(select 1 from public.staff s where s.business_id=p_business_id and s.user_id=auth.uid() and coalesce(s.active,true)=true) then raise exception 'not authorized for business';end if;
 -- posted_by is a FK to staff(id); auth.uid() is an auth.users id and violates it.
 select s.id into v_posted_by from public.staff s where s.business_id=p_business_id and s.user_id=auth.uid() and coalesce(s.active,true)=true limit 1;
 if v_posted_by is null then raise exception 'staff identity required'; end if;
 if p_lines is null or jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)<2 then raise exception 'journal entry requires at least two lines';end if;
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_account_id:=(v_line->>'account_id')::uuid;
  if v_account_id is null or not exists(select 1 from public.accounts a where a.id=v_account_id and a.business_id=p_business_id and coalesce(a.is_active,true)) then raise exception 'invalid account for business';end if;
  if coalesce((v_line->>'debit')::numeric,0)<0 or coalesce((v_line->>'credit')::numeric,0)<0 then raise exception 'debit and credit cannot be negative';end if;
  if coalesce((v_line->>'debit')::numeric,0)=0 and coalesce((v_line->>'credit')::numeric,0)=0 then raise exception 'each journal line must have a debit or credit';end if;
  if coalesce((v_line->>'debit')::numeric,0)>0 and coalesce((v_line->>'credit')::numeric,0)>0 then raise exception 'a journal line cannot contain both debit and credit';end if;
  v_debit:=v_debit+coalesce((v_line->>'debit')::numeric,0);v_credit:=v_credit+coalesce((v_line->>'credit')::numeric,0);
 end loop;
 if round(v_debit,2)<>round(v_credit,2) then raise exception 'journal entry is not balanced: debit % credit %',v_debit,v_credit;end if;
 v_entry_number:='JE-'||to_char(clock_timestamp(),'YYYYMMDDHH24MISSMS')||'-'||substr(gen_random_uuid()::text,1,8);
 insert into public.journal_entries(business_id,entry_number,date,reference,description,status,posted_by,posted_at,currency,created_at,updated_at) values(p_business_id,v_entry_number,p_date,p_reference,p_description,'posted',v_posted_by,now(),coalesce(p_currency,'NGN'),now(),now()) returning id into v_entry_id;
 for v_line in select value from jsonb_array_elements(p_lines) loop insert into public.journal_lines(business_id,journal_entry_id,account_id,debit,credit,description,currency,created_at) values(p_business_id,v_entry_id,(v_line->>'account_id')::uuid,coalesce((v_line->>'debit')::numeric,0),coalesce((v_line->>'credit')::numeric,0),v_line->>'description',coalesce((v_line->>'currency'),p_currency,'NGN'),now());end loop;
 return v_entry_id;
end;$$;
revoke all on function public.create_journal_entry_with_lines(uuid,date,text,text,text,jsonb) from public;
grant execute on function public.create_journal_entry_with_lines(uuid,date,text,text,text,jsonb) to authenticated;

notify pgrst, 'reload schema';
