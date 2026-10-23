-- Restore the production-only trigger behavior the candidate dropped, and repair
-- the two function bugs found while deciding the second trigger's fate.
--
-- WHY
-- A catalog comparison showed 47 production triggers absent from the candidate.
-- The owner asked for an explicit preserve/replace/retire decision on the two that
-- carry real behavior, because a name comparison cannot prove removal is safe.
-- The effects were measured with scripts/probe_production_only_trigger_behavior.sql
-- rather than inferred.
--
--   TRIGGER 1: on_business_created_defaults -> handle_new_business_defaults
--     DECISION: PRESERVE. This migration reattaches it and backfills.
--
--     Creating a business seeds business_entitlements, business_branding and a
--     default 7.5% Nigeria VAT row. Production seeds 1/1/1. The candidate seeds
--     0/0/0: it defines handle_new_business_defaults verbatim but never attaches
--     it, and its business-creation RPCs (bootstrap_business,
--     create_business_and_owner) do not seed the rows themselves either.
--
--     This is a launch blocker, not a cosmetic gap. With no entitlement row,
--     get_effective_business_entitlement returns {"authorized": false},
--     useToolAccess sets hasAccess false, and useTeamLimit keeps its default.
--     A brand-new customer therefore has core navigation denied and a wrong team
--     limit until the first successful payment happens to write a row. That
--     breaks the journey BEFORE checkout, and no amount of payment-path work
--     fixes it.
--
--   TRIGGER 2: post_invoice_to_ledger
--     DECISION: RETIRE production's trigger. Do NOT attach a replacement here.
--
--     Production's trigger has never worked. It calls avenize_post_journal_entry,
--     which does `select user_id from public.get_current_staff()`, but
--     get_current_staff returns only (id, business_id, role). Moving any invoice
--     to 'sent' therefore raises `column "user_id" does not exist` and aborts the
--     write. Production has 0 invoices and 0 journal entries, which is consistent
--     with the path being unusable rather than merely unused.
--
--     The candidate replaced the trigger function with a 7-argument RPC,
--     avenize_post_invoice_to_ledger, and attached it to nothing. Nothing calls it:
--     no trigger, no function, no app code. The app never moves an invoice to
--     'sent' at all (it creates invoices through create_invoice, which leaves them
--     'draft', and updates them only through record_invoice_payment).
--
--     So no customer journey depends on invoice->ledger posting, and attaching a
--     corrected trigger would be a production behavior change that this
--     certification does not require and the owner has not approved. It would also
--     be unsafe as written: the candidate RPC requires a tax account whenever
--     vat_amount > 0, and ensure_business_default_accounts creates only 1000
--     (Cash), 1100 (AR) and 4000 (Revenue) - no VAT or WHT account. Attaching the
--     trigger would make sending a VAT-bearing invoice fail. Invoice accounting is
--     post-ads finance scope.
--
--     The RPC is still repaired below, because it is broken dead code and the
--     repair is safe and cheap. Whether to wire invoice posting into the ledger is
--     a separate decision for the owner.
--
-- WHAT THIS MIGRATION DOES
--   a. Repairs avenize_post_journal_entry. Production's broken
--      `(select user_id from public.get_current_staff() limit 1)` becomes the
--      candidate's already-correct `s.id` selection. This repairs a live defect
--      reachable through verify_business_os_downstream_effects.
--   b. Repairs avenize_post_invoice_to_ledger's first statement, which assigns the
--      whole get_current_staff() row to a uuid
--      (`v_staff_id := public.get_current_staff()`). That raises
--      `invalid input syntax for type uuid: "(...)"` on every call, so the RPC is
--      unusable even if something called it.
--   c. Attaches on_business_created_defaults to businesses, using the function the
--      candidate already defines verbatim.
--   d. Backfills the three default rows for businesses created while the trigger
--      was missing, so existing customers are not left denied.
--
-- SAFETY
--   * Idempotent: `create or replace function`, `drop trigger if exists` then
--     `create trigger`, and `on conflict do nothing` inserts. Safe to re-run.
--   * No customer plan is changed. The backfill inserts only rows that are absent
--     and never updates an existing row.
--   * handle_new_business_defaults is SECURITY DEFINER with a pinned search_path,
--     as the candidate already defines it. It performs no privilege escalation: it
--     inserts default rows for the business being created.
--   * Nothing is dropped except the retired production trigger, which has never
--     fired successfully.

-- ---------------------------------------------------------------------------
-- a. Repair the journal-entry RPC. Production selects a non-existent user_id
--    column; select the staff id instead.
-- ---------------------------------------------------------------------------
do $repair$
declare
  v_src text;
  v_fixed text;
  v_sig text := 'public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text)';
begin
  if to_regprocedure(v_sig) is null then
    raise notice 'avenize_post_journal_entry not found; skipping repair';
    return;
  end if;

  select prosrc into v_src
  from pg_proc
  where oid = to_regprocedure(v_sig);

  if v_src like '%(select user_id from public.get_current_staff() limit 1)%' then
    v_fixed := replace(
      v_src,
      '(select user_id from public.get_current_staff() limit 1)',
      '(select s.id from public.get_current_staff() s where s.business_id = p_business_id limit 1)'
    );
    execute format(
      'create or replace function public.avenize_post_journal_entry(%s) returns %s language plpgsql security definer set search_path = public, extensions, auth, storage, pg_temp as %L',
      pg_get_function_arguments(to_regprocedure(v_sig)),
      pg_get_function_result(to_regprocedure(v_sig)),
      v_fixed
    );
    raise notice 'repaired avenize_post_journal_entry: user_id -> s.id';
  else
    raise notice 'avenize_post_journal_entry does not select user_id; no change needed';
  end if;
end
$repair$;

-- ---------------------------------------------------------------------------
-- b. Repair avenize_post_invoice_to_ledger's row-to-uuid assignment. The function
--    returns a row; it cannot be assigned to a uuid variable.
-- ---------------------------------------------------------------------------
do $repair$
declare
  v_src text;
  v_fixed text;
  v_sig text := 'public.avenize_post_invoice_to_ledger(uuid,uuid,uuid,uuid,uuid,uuid,text)';
begin
  if to_regprocedure(v_sig) is null then
    raise notice 'avenize_post_invoice_to_ledger not found; skipping repair';
    return;
  end if;

  select prosrc into v_src
  from pg_proc
  where oid = to_regprocedure(v_sig);

  if v_src like '%v_staff_id := public.get_current_staff()%' then
    v_fixed := replace(
      v_src,
      'v_staff_id := public.get_current_staff();',
      'select s.id into v_staff_id from public.get_current_staff() s where s.business_id = p_business_id limit 1;'
    );
    -- The function also falls back to v_invoice.issued_at, but the candidate's
    -- invoices table has no issued_at column (production does). Referencing it
    -- raises `record "v_invoice" has no field "issued_at"`, so the call could
    -- never succeed. Drop the fallback; issue_date is the column the candidate
    -- actually has.
    if v_fixed like '%v_invoice.issued_at%' then
      v_fixed := replace(
        v_fixed,
        'coalesce(v_invoice.issue_date, v_invoice.issued_at::date, current_date)',
        'coalesce(v_invoice.issue_date, current_date)'
      );
      raise notice 'repaired avenize_post_invoice_to_ledger: dropped issued_at fallback (column absent)';
    end if;
    execute format(
      'create or replace function public.avenize_post_invoice_to_ledger(%s) returns %s language plpgsql security invoker set search_path = public, pg_temp as %L',
      pg_get_function_arguments(to_regprocedure(v_sig)),
      pg_get_function_result(to_regprocedure(v_sig)),
      v_fixed
    );
    raise notice 'repaired avenize_post_invoice_to_ledger: row assignment -> s.id';
  else
    raise notice 'avenize_post_invoice_to_ledger does not assign a row to a uuid; no change needed';
  end if;
end
$repair$;

-- ---------------------------------------------------------------------------
-- c. Preserve business-creation defaults.
-- ---------------------------------------------------------------------------
drop trigger if exists on_business_created_defaults on public.businesses;
create trigger on_business_created_defaults
  after insert on public.businesses
  for each row execute function public.handle_new_business_defaults();

-- ---------------------------------------------------------------------------
-- d. Backfill for businesses created while the trigger was missing. Inserts only
--    absent rows; an existing plan is never modified.
-- ---------------------------------------------------------------------------
insert into public.business_entitlements (business_id)
select b.id from public.businesses b
where not exists (
  select 1 from public.business_entitlements e where e.business_id = b.id
)
on conflict (business_id) do nothing;

insert into public.business_branding (business_id)
select b.id from public.businesses b
where not exists (
  select 1 from public.business_branding br where br.business_id = b.id
)
on conflict (business_id) do nothing;

insert into public.tax_configurations (business_id, tax_type, name, rate_percentage, is_active)
select b.id, 'vat', 'Nigeria VAT', 7.5, true
from public.businesses b
where not exists (
  select 1 from public.tax_configurations tc
  where tc.business_id = b.id and tc.is_active = true
);
