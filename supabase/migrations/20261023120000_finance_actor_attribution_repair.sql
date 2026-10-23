-- Finance actor attribution repair
--
-- Three finance functions select `user_id` from `public.get_current_staff()`,
-- which is declared `RETURNS TABLE(id uuid, business_id uuid, role text)` and has
-- no `user_id` column. Every call raises 42703:
--
--   avenize_post_journal_entry   -- journal posting, incl. issued invoices
--   avenize_close_fiscal_period  -- fiscal period closure
--   avenize_reconcile_bank_account -- bank reconciliation
--
-- Because `post_invoice_to_ledger` (AFTER INSERT OR UPDATE OF status ON invoices)
-- calls avenize_post_journal_entry, issuing an invoice with status='sent' fails
-- and the invoice is not created.
--
-- The repair is per-caller, because the three actor columns do NOT share a
-- referential contract:
--
--   journal_entries.posted_by            -> FK to staff(id)   (validated)
--   avenize_fiscal_periods.closed_by     -> no FK
--   avenize_bank_reconciliations.reconciled_by -> no FK
--
-- so a single replacement would be wrong for at least one caller:
--
--   * posted_by MUST be a staff id. `auth.uid()` is an auth.users id, and
--     staff.id is a distinct uuid (staff.id has no FK to auth.users, and
--     create_business_and_owner inserts staff rows without setting id), so
--     auth.uid() would violate the FK. Use the acting staff row's id, scoped to
--     the business being posted to.
--   * closed_by / reconciled_by carry an auth.users id by convention: the sibling
--     columns payments.reconciled_by, vat_records.reconciled_by and
--     platform_incidents.closed_by are all written as auth.uid(). Use auth.uid().
--
-- The original expression `(select user_id from public.get_current_staff() limit 1)`
-- evaluated to auth.uid() for the two unfenced columns -- get_current_staff()
-- filters on `s.user_id = auth.uid()` -- so auth.uid() is the faithful
-- replacement, not a reinterpretation. It was also unscoped: `limit 1` with no
-- business predicate, which would misattribute a user who is staff in more than
-- one business. The staff lookup below is scoped by business.
--
-- Second defect on the same path: journal_entries.entry_number is NOT NULL with
-- no default and no trigger, and avenize_post_journal_entry's INSERT omits it.
-- The 42703 above masked it (42703 is raised while planning the INSERT, before the
-- NOT NULL check at execution), so fixing only the actor column would still leave
-- invoice issuance failing with 23502. The value is generated the same way as the
-- working analogue create_journal_entry_with_lines, which supplies
-- 'JE-'||clock_timestamp()||uuid-fragment for this exact table, rather than via
-- get_next_entry_number() -- that helper reads an unscoped business_id from
-- get_current_staff() and computes MAX+1 without locking, so it is both
-- misattributing and race-prone. Correcting it is out of scope here and is
-- recorded as a separate finding.
--
-- avenize_reconcile_bank_account carried two more defects beyond the actor column,
-- each of which fails on its own once that is fixed; they are documented at the
-- function below.
--
-- Authorization behaviour is unchanged: each function keeps its existing
-- `if not exists (select 1 from public.get_current_staff() s where
-- s.business_id = p_business_id)` membership check, keeps its language,
-- volatility, search_path and SECURITY INVOKER context, and no signature or grant
-- changes.

-- ---------------------------------------------------------------- posted_by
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
) returns uuid
language plpgsql
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare
  v_id uuid;
  v_total_debit numeric := 0;
  v_total_credit numeric := 0;
  v_account uuid;
  v_debit numeric;
  v_credit numeric;
  v_period_status text;
  v_actor_staff uuid;
  v_entry_number text;
  v_source_type text := coalesce(nullif(btrim(p_source_type), ''), 'avenize_post_journal_entry');
  v_reference text := coalesce(nullif(btrim(p_idempotency_key), ''), nullif(btrim(p_reference), ''));
begin
  if not exists (select 1 from public.get_current_staff() s where s.business_id = p_business_id) then raise exception 'Business access denied'; end if;

  -- Acting staff row, scoped to the business being posted to. posted_by has an FK
  -- to staff(id), so this must be the staff id, never auth.uid().
  select s.id into v_actor_staff from public.get_current_staff() s where s.business_id = p_business_id limit 1;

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

  -- entry_number is NOT NULL and unique per business. Same collision-resistant
  -- shape as create_journal_entry_with_lines.
  v_entry_number := 'JE-' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS') || '-' || substr(gen_random_uuid()::text, 1, 8);

  insert into public.journal_entries(business_id,entry_number,date,description,status,posted_by,posted_at,reference,source_type,source_id,currency)
  values(p_business_id,v_entry_number,p_entry_date,p_description,'posted',v_actor_staff,now(),v_reference,v_source_type,p_source_id,p_currency)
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
end;$function$;

revoke execute on function public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) from public, anon;
grant execute on function public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) to authenticated;

-- --------------------------------------------------------------- closed_by
-- avenize_fiscal_periods.closed_by has no FK and follows the auth.uid()
-- convention, so the auth user id is correct here.
create or replace function public.avenize_close_fiscal_period(p_business_id uuid, p_period_id uuid)
returns boolean
language plpgsql
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
begin
  if not exists (select 1 from public.get_current_staff() s where s.business_id = p_business_id) then raise exception 'Business access denied'; end if;
  update public.avenize_fiscal_periods set status='closed',closed_at=now(),closed_by=auth.uid() where id=p_period_id and business_id=p_business_id and status <> 'closed';
  return found;
end;
$function$;

revoke execute on function public.avenize_close_fiscal_period(uuid,uuid) from public, anon;
grant execute on function public.avenize_close_fiscal_period(uuid,uuid) to authenticated;

-- ---------------------------------------------------------- reconciled_by
-- avenize_bank_reconciliations.reconciled_by has no FK and follows the auth.uid()
-- convention (payments.reconciled_by is written the same way).
--
-- Two further defects are repaired here, both of which made this function fail
-- even once the actor column was fixed:
--
--   * The UPDATE assigned `difference`, which is
--     `generated always as (statement_closing_balance - ledger_closing_balance)`,
--     so Postgres rejects the write with 428C9 "column can only be updated to
--     DEFAULT". The value is derived; the function must not write it.
--   * The UPDATE set status='exception' when the balances did not agree, but
--     avenize_bank_reconciliations_status_check allows only
--     ('open','reconciled','locked'). 'exception' is the vocabulary of the
--     separate table avenize_reconciliation_runs (('open','matched','exception',
--     'closed')), which is where it appears to have been copied from. No code
--     reads avenize_bank_reconciliations.status expecting 'exception'.
--     The intent -- that a reconciliation which does not agree is not a
--     reconciliation -- is kept, using a value the constraint allows: the row
--     goes to 'open'. It is deliberately not left at a stale 'reconciled' from an
--     earlier zero-difference run, because the balances no longer agree.
--     'locked' is terminal and is not reopened.
create or replace function public.avenize_reconcile_bank_account(p_business_id uuid, p_reconciliation_id uuid)
returns boolean
language plpgsql
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare v_difference numeric;
begin
  if not exists (select 1 from public.get_current_staff() s where s.business_id = p_business_id) then raise exception 'Business access denied'; end if;
  select statement_closing_balance-ledger_closing_balance into v_difference from public.avenize_bank_reconciliations where id=p_reconciliation_id and business_id=p_business_id for update;
  if not found then raise exception 'Reconciliation not found'; end if;
  update public.avenize_bank_reconciliations set status=case when v_difference=0 then 'reconciled' when status='locked' then status else 'open' end,reconciled_by=case when v_difference=0 then auth.uid() else null end,reconciled_at=case when v_difference=0 then now() else null end where id=p_reconciliation_id and business_id=p_business_id;
  return v_difference=0;
end;
$function$;

revoke execute on function public.avenize_reconcile_bank_account(uuid,uuid) from public, anon;
grant execute on function public.avenize_reconcile_bank_account(uuid,uuid) to authenticated;
