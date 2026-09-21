-- Serialized, database-backed rate limit for subscription checkout creation.
--
-- `payment_transactions` is the single payment ledger and the only place a
-- checkout attempt is recorded. Bounding attempts here (rather than only in
-- the edge function) means a repeated or concurrent caller cannot flood the
-- ledger or amplify provider initialization calls: the guard runs inside the
-- same transaction that inserts the ledger row.
--
-- The advisory lock serializes concurrent attempts for one business so the
-- count is exact under concurrency; it is released when the transaction ends.

create or replace function public.enforce_subscription_checkout_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_window_seconds integer := 60;
  v_max_attempts integer := 10;
  v_recent integer;
begin
  -- Only checkout creation is rate limited; settlement and refund writes are
  -- provider-driven and must never be blocked by this guard.
  if new.kind is distinct from 'subscription_checkout' then
    return new;
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended('subscription_checkout:' || new.business_id::text, 0)
  );

  select count(*)
    into v_recent
  from public.payment_transactions pt
  where pt.business_id = new.business_id
    and pt.kind = 'subscription_checkout'
    and pt.created_at > now() - make_interval(secs => v_window_seconds);

  if v_recent >= v_max_attempts then
    raise exception 'Too many checkout attempts. Please wait a moment and try again.'
      using errcode = '54000';
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_subscription_checkout_rate_limit() from public, anon, authenticated;

drop trigger if exists trg_payment_checkout_rate_limit on public.payment_transactions;
create trigger trg_payment_checkout_rate_limit
before insert on public.payment_transactions
for each row execute function public.enforce_subscription_checkout_rate_limit();

comment on function public.enforce_subscription_checkout_rate_limit() is
  'Security boundary: serialized per-business rate limit on subscription checkout ledger inserts.';