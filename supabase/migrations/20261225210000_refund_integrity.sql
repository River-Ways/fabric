-- ============================================================================
-- Ads Gate F-03 — refund and reversal integrity
--
-- STATUS: INCLUDED IN THE CANONICAL MIGRATION CHAIN.
-- The migration has passed a clean PostgreSQL chain replay in CI, including
-- its refund integrity regression suite. This does not assert that the
-- migration is present in the production Supabase ledger; production
-- application must be verified separately before release certification.
--
-- THE DEFECT
--   There was no refund path at all. `paystack-webhook` routed only
--   `charge.success` and `charge.failed`; every other event, including
--   `refund.processed`, returned `{status:'ignored'}`. Nothing anywhere wrote
--   `payment_transactions.status = 'refunded'` — the transition guard permits
--   it (success -> refunded) and it was never used. The legacy `payment_refunds`
--   table (040) cannot record a subscription refund either: its `payment_id` is
--   NOT NULL and references the accounting `payments` table, which has no row
--   for a subscription checkout.
--
--   Consequence: a customer refunded in Paystack kept an active subscription and
--   a paid entitlement indefinitely. Money returned, access retained, no record.
--
-- SEMANTICS — one action is not the same as another
--
--   event            ledger              subscription        entitlement
--   ---------------  ------------------  ------------------  -----------------
--   full refund      success -> refunded cancelled           -> free (immediate)
--   partial refund   success (unchanged) unchanged            unchanged
--   reversal/dispute success -> refunded cancelled           -> free (immediate)
--   before settle    unchanged           none                 none (recorded only)
--
--   Partial refunds deliberately do NOT revoke access: the customer received
--   some money back but kept the purchase. Treating every refund as a revocation
--   would cut off customers who were given a goodwill credit.
--
--   Full refunds revoke IMMEDIATELY rather than at period end. This is a policy
--   choice, not a technical necessity: the money was returned, so the access it
--   bought ends. It is recorded here as a decision requiring business sign-off;
--   the alternative (honour the paid period) is a one-line change to the
--   subscription status this function writes.
--
--   A refund that arrives BEFORE settlement is recorded but changes nothing.
--   The ledger transition guard forbids pending -> refunded, and there is no
--   entitlement to revoke yet. If the payment later settles, a fresh refund
--   event will apply against the settled row.
--
-- HISTORY IS PRESERVED
--   The original payment is never rewritten as failed. `paid_at`, `verified_at`
--   and `amount_cents` stay intact; only `status` moves to `refunded`, which is
--   what it is. The refund itself is a separate row with its own amount,
--   reference and timestamp.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Refund events — the idempotency key is the provider's refund id
-- ---------------------------------------------------------------------------
-- Deliberately a new table rather than a change to `payment_refunds` (040): that
-- one is keyed to accounting `payments` rows and cannot hold a subscription
-- refund. Its data is left untouched.
create table if not exists public.payment_refund_events (
  id                uuid primary key default gen_random_uuid(),
  business_id       uuid not null references public.businesses(id) on delete cascade,
  provider          text not null,
  provider_reference text not null,
  refund_id         text not null,
  event_type        text not null,
  amount_cents      bigint not null,
  currency          text not null default 'NGN',
  scope             text not null check (scope in ('full', 'partial', 'reversal', 'pre_settlement')),
  ledger_status_before text,
  applied_at        timestamptz not null default now(),
  metadata          jsonb not null default '{}'::jsonb,

  -- One provider refund id may be applied once. Duplicate delivery is absorbed
  -- by this constraint, not by an application-level check.
  constraint payment_refund_events_identity_key unique (provider, refund_id),

  constraint payment_refund_events_provider_check check (provider in ('paystack', 'paddle')),
  constraint payment_refund_events_amount_check check (amount_cents > 0)
);

comment on table public.payment_refund_events is
  'Ads Gate F-03: one row per provider refund/reversal applied to a payment. '
  'Unique (provider, refund_id) makes duplicate delivery idempotent. The original '
  'payment row keeps its history; only its status moves to refunded.';

create index if not exists idx_payment_refund_events_reference
  on public.payment_refund_events (provider, provider_reference, applied_at desc);

alter table public.payment_refund_events enable row level security;

drop policy if exists payment_refund_events_no_client on public.payment_refund_events;
create policy payment_refund_events_no_client on public.payment_refund_events
  for all to authenticated using (false) with check (false);

-- ---------------------------------------------------------------------------
-- 2. The refund decision
-- ---------------------------------------------------------------------------
create or replace function public.apply_payment_refund(
  p_provider        text,
  p_reference       text,
  p_refund_id       text,
  p_amount_cents    bigint,
  p_event_type      text,
  p_metadata        jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_ledger        public.payment_transactions;
  v_refunded      bigint;
  v_scope         text;
  v_kind          text;
  v_inserted      uuid;
  v_entitlement   text;
begin
  if coalesce(btrim(p_reference), '') = '' or coalesce(btrim(p_refund_id), '') = '' then
    raise exception 'reference and refund id are required' using errcode = '22023';
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    raise exception 'amount_cents must be positive' using errcode = '22023';
  end if;

  v_kind := case
              when p_event_type like 'charge.dispute%' then 'reversal'
              else 'refund'
            end;

  -- Lock the payment so a refund and a settlement cannot interleave.
  select * into v_ledger
    from public.payment_transactions
   where provider = lower(p_provider)
     and provider_reference = p_reference
     for update;

  if not found then
    return jsonb_build_object('applied', false, 'reason', 'unknown_reference');
  end if;

  -- Idempotency: the refund id is the key. A duplicate delivery inserts nothing.
  insert into public.payment_refund_events (
    business_id, provider, provider_reference, refund_id, event_type,
    amount_cents, currency, scope, ledger_status_before, metadata
  )
  values (
    v_ledger.business_id, lower(p_provider), p_reference, p_refund_id, v_kind,
    p_amount_cents, v_ledger.currency, 'pre_settlement', v_ledger.status,
    coalesce(p_metadata, '{}'::jsonb)
  )
  on conflict (provider, refund_id) do nothing
  returning id into v_inserted;

  if v_inserted is null then
    return jsonb_build_object('applied', false, 'already_applied', true,
                              'business_id', v_ledger.business_id);
  end if;

  -- A refund before settlement is recorded, nothing more. The transition guard
  -- forbids pending -> refunded and there is no entitlement to revoke yet.
  if v_ledger.status <> 'success' then
    return jsonb_build_object(
      'applied', false,
      'reason', 'not_settled',
      'status', v_ledger.status,
      'business_id', v_ledger.business_id
    );
  end if;

  -- Full or partial? Cumulative across every refund applied to this payment.
  select coalesce(sum(amount_cents), 0) into v_refunded
    from public.payment_refund_events
   where provider = lower(p_provider)
     and provider_reference = p_reference
     and ledger_status_before = 'success';

  if v_kind = 'reversal' then
    v_scope := 'reversal';
  elsif v_refunded >= v_ledger.amount_cents then
    v_scope := 'full';
  else
    v_scope := 'partial';
  end if;

  update public.payment_refund_events
     set scope = v_scope
   where id = v_inserted;

  -- Partial refunds leave access alone: the customer kept the purchase.
  if v_scope = 'partial' then
    return jsonb_build_object(
      'applied', true,
      'refund_scope', 'partial',
      'refunded_cents', v_refunded,
      'business_id', v_ledger.business_id
    );
  end if;

  -- Full refund or reversal: the money is going back, so the access it bought
  -- ends now. The payment row keeps paid_at / verified_at / amount_cents — only
  -- its status moves, which is the truthful description of what happened.
  update public.payment_transactions
     set status     = 'refunded',
         metadata   = coalesce(v_ledger.metadata, '{}'::jsonb)
                      || jsonb_build_object('refund_scope', v_scope,
                                            'refund_id', p_refund_id,
                                            'refund_event', v_kind),
         updated_at = now()
   where id = v_ledger.id;

  -- The AFTER trigger sync_entitlement_from_subscription downgrades the
  -- entitlement to free inside this same transaction.
  update public.business_subscriptions
     set status       = 'cancelled',
         cancelled_at = now(),
         updated_at   = now()
   where business_id = v_ledger.business_id
     and status = 'active';

  select e.plan into v_entitlement
    from public.business_entitlements e
   where e.business_id = v_ledger.business_id;

  return jsonb_build_object(
    'applied', true,
    'refund_scope', v_scope,
    'refunded_cents', v_refunded,
    'business_id', v_ledger.business_id,
    'ledger_status', 'refunded',
    'entitlement_plan', v_entitlement
  );
end;
$fn$;

comment on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) is
  'Ads Gate F-03: apply a provider refund/reversal to a settled payment. Full '
  'refunds and reversals move the ledger to refunded and cancel the subscription '
  '(the trigger downgrades the entitlement to free); partial refunds leave access '
  'untouched; a refund before settlement is recorded only. Idempotent on '
  '(provider, refund_id). service_role only.';

do $grants$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) to service_role';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from authenticated';
    execute 'revoke all on table public.payment_refund_events from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from anon';
  end if;
end
$grants$;

revoke all on function public.apply_payment_refund(text, text, text, bigint, text, jsonb) from public;
