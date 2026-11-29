-- ============================================================================
-- AVZ-26 — make expense-claim approval idempotent (audit-field stability)
-- ============================================================================
-- DEFECT (found by tests/database/48_financial_ledger_extended.sql):
--
--   approve_expense_claim unconditionally runs
--
--       UPDATE expense_claims SET status='approved', approved_by=..., approved_at=now(), ...
--
--   so approving an ALREADY-approved claim re-stamps approved_at with the time
--   of the second call. approved_at is the audit record of WHEN the claim was
--   approved. Overwriting it on a repeat call destroys that fact: the recorded
--   approval time becomes "the most recent time somebody pressed the button".
--
--   The authorization checks are correct and are preserved verbatim — the fix
--   only stops the no-op case from rewriting the record. The claim is read
--   FOR UPDATE first, so the early return is race-safe: a concurrent second
--   approver blocks on the row lock and then observes status='approved'.
--
-- SECURITY: unchanged. SECURITY DEFINER, the same search_path allow-list, the
-- same caller-is-an-approver check, the same p_approved_by-must-be-the-caller
-- check, and the same cross-tenant check (the claim's staff member must belong
-- to the caller's business). Only the redundant write is removed.
--
-- Grants: CREATE OR REPLACE FUNCTION preserves the existing ACL, and the
-- explicit grant below is re-asserted so the surface is identical whether this
-- file runs against an existing database or a fresh one.
-- ============================================================================

create or replace function public.approve_expense_claim(
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text default null
)
returns public.expense_claims
language plpgsql
security definer
set search_path to 'public', 'extensions', 'auth', 'pg_temp'
as $function$
declare
  v_staff public.staff%rowtype;
  v_claim public.expense_claims%rowtype;
begin
  select * into v_staff
    from public.staff
   where user_id = auth.uid()
     and coalesce(is_active, active, true)
   limit 1;

  if v_staff.id is null
     or v_staff.role not in ('owner','admin','manager')
     or p_approved_by is distinct from v_staff.id then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  select * into v_claim
    from public.expense_claims
   where id = p_claim_id
   for update;

  if v_claim.id is null
     or not exists (
       select 1 from public.staff s
        where s.id = v_claim.staff_id
          and s.business_id = v_staff.business_id) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  -- Idempotent: an already-approved claim keeps its original approval record.
  if v_claim.status = 'approved' then
    return v_claim;
  end if;

  update public.expense_claims
     set status = 'approved',
         approved_by = v_staff.id,
         approved_at = now(),
         approver_comments = p_comments,
         updated_at = now()
   where id = p_claim_id;

  return (select ec from public.expense_claims ec where ec.id = p_claim_id);
end
$function$;

grant execute on function public.approve_expense_claim(uuid, uuid, text) to authenticated;
