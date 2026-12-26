-- Refund/settlement ordering invariant.
--
-- A pre-settlement refund is reconciled by an AFTER UPDATE trigger on
-- payment_transactions. That reconciliation can mark the payment refunded and
-- cancel access before settle_payment finishes its subscription upsert.
-- This BEFORE trigger makes the ledger authoritative: a subscription write
-- cannot activate a plan using a payment reference that is already refunded.
-- A later, distinct successful payment has a different reference and can
-- activate normally.

create or replace function public.prevent_activation_from_refunded_payment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $guard$
begin
  if new.status = 'active'
     and new.last_payment_reference is not null
     and exists (
       select 1
         from public.payment_transactions p
        where p.business_id = new.business_id
          and p.provider = lower(new.provider)
          and p.provider_reference = new.last_payment_reference
          and p.status = 'refunded'
     )
  then
    new.status := 'cancelled';
    new.cancelled_at := coalesce(new.cancelled_at, pg_catalog.now());
    new.cancel_at_period_end := false;
  end if;

  return new;
end;
$guard$;

drop trigger if exists trg_prevent_activation_from_refunded_payment
  on public.business_subscriptions;

create trigger trg_prevent_activation_from_refunded_payment
before insert or update of status, last_payment_reference, business_id, provider
on public.business_subscriptions
for each row
execute function public.prevent_activation_from_refunded_payment();

revoke all on function public.prevent_activation_from_refunded_payment()
  from public, anon, authenticated;

comment on function public.prevent_activation_from_refunded_payment() is
  'Prevents a subscription from becoming active when its matching payment ledger reference is refunded; preserves later activation from a distinct successful payment.';
