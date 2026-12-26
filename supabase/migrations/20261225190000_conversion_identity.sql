-- ============================================================================
-- Ads Gate F-02 — durable conversion identity
--
-- STATUS: INCLUDED IN THE CANONICAL MIGRATION CHAIN.
-- The migration has passed a clean PostgreSQL chain replay in CI, including
-- the durable identity/claim ACL regression suite. This does not assert that
-- the migration is present in the production Supabase ledger; production
-- application must be verified separately before any release certification.
--
-- WHY
--   F-01 made conversion eligibility a server decision. F-02 makes the
--   *identity* of a reported conversion durable. Before this, duplicate
--   suppression was client-local: `sessionStorage` per tab (metaPixel.ts) and an
--   in-memory Set (payments.ts). A second tab, a reload with cleared storage, or
--   a second browser all re-reported the same purchase. Advertising revenue was
--   therefore over-counted, which is the failure this table prevents.
--
-- WHAT
--   `public.conversion_claims` holds one row per conversion that Avenize has
--   authorised for reporting. The unique key `(provider, reference)` is the
--   durable identity: the provider's transaction reference, scoped by provider
--   because two providers can issue the same string.
--
--   A row is inserted only AFTER the server has established that payment,
--   ledger and entitlement agree (F-01). A blocked conversion never reaches this
--   table, so a block never consumes an identity — a later legitimate retry with
--   the same reference still converts.
--
--   The claim is a single atomic `insert ... on conflict do nothing`, so
--   concurrent requests serialise on the unique index: exactly one wins, the
--   rest are told `already_claimed` and must not emit.
--
-- WHO
--   Nobody with a browser session can read or write this table. Writes happen
--   only through `claim_purchase_conversion`, which is granted to `service_role`
--   alone (the edge function runtime). RLS is enabled with an explicit deny-all
--   policy so that a later `GRANT` cannot quietly expose it.
--
-- DELIBERATE TRADE-OFF
--   There is no expiry or release. If the browser claims a conversion and the
--   measurement request is then blocked by an ad blocker, that conversion is
--   lost rather than retried. Under-reporting is recoverable from the ledger;
--   over-reporting spends ad budget against revenue that did not happen. The
--   gate chooses the first.
-- ============================================================================

create table if not exists public.conversion_claims (
  id             uuid primary key default gen_random_uuid(),
  business_id    uuid not null references public.businesses(id) on delete cascade,
  provider       text not null,
  reference      text not null,
  plan_code      text,
  value_cents    bigint not null,
  currency       text not null,
  claimed_by     text not null default 'edge',
  claimed_at     timestamptz not null default now(),

  -- The durable conversion identity. One purchase, one row, regardless of how
  -- many tabs, reloads or browsers observe it.
  constraint conversion_claims_identity_key unique (provider, reference),

  constraint conversion_claims_provider_check check (provider in ('paystack', 'paddle')),
  constraint conversion_claims_provider_case check (provider = lower(provider)),
  constraint conversion_claims_reference_check check (length(reference) between 1 and 200),
  constraint conversion_claims_value_check check (value_cents > 0),
  constraint conversion_claims_currency_check check (length(currency) between 3 and 3)
);

comment on table public.conversion_claims is
  'Ads Gate: one row per purchase conversion Avenize has authorised for reporting. '
  'Unique (provider, reference) is the durable identity; rows are inserted only for '
  'conversions that passed payment+ledger+entitlement checks. Never deleted — a '
  'refund or reversal is recorded as a later correction, not by removing history.';

comment on column public.conversion_claims.claimed_by is
  'Provenance of the claim: which server path authorised it (e.g. paystack-verify). '
  'The browser is never a claimant and never sees this table.';

-- Reconciliation read path: "what did this business convert, in order".
create index if not exists idx_conversion_claims_business_claimed
  on public.conversion_claims (business_id, claimed_at desc);

alter table public.conversion_claims enable row level security;

-- Deny-all for browser sessions. No policy permits anything; the policy exists
-- so the intent is explicit and a future permissive grant cannot expose the
-- table silently.
drop policy if exists conversion_claims_no_client on public.conversion_claims;
create policy conversion_claims_no_client on public.conversion_claims
  for all to authenticated using (false) with check (false);

-- ---------------------------------------------------------------------------
-- Claim: the only writer
-- ---------------------------------------------------------------------------
-- Returns exactly one of:
--   { claimed: true,  already_claimed: false, id, claimed_at }
--   { claimed: false, already_claimed: true,  id, claimed_at, claimed_by, business_id }
--
-- `already_claimed` carries the existing business_id so the caller can detect a
-- reference reuse across tenants and alert, rather than assuming a benign retry.
create or replace function public.claim_purchase_conversion(
  p_business_id uuid,
  p_provider    text,
  p_reference   text,
  p_plan_code   text,
  p_value_cents bigint,
  p_currency    text,
  p_claimed_by  text default 'edge'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_provider text := lower(coalesce(p_provider, ''));
  v_id       uuid;
  v_existing public.conversion_claims;
begin
  if p_business_id is null or coalesce(btrim(p_reference), '') = '' then
    raise exception 'business_id and reference are required' using errcode = '22023';
  end if;
  if p_value_cents is null or p_value_cents <= 0 then
    raise exception 'value_cents must be positive' using errcode = '22023';
  end if;
  if v_provider not in ('paystack', 'paddle') then
    raise exception 'unsupported provider: %', p_provider using errcode = '22023';
  end if;

  insert into public.conversion_claims
    (business_id, provider, reference, plan_code, value_cents, currency, claimed_by)
  values
    (p_business_id, v_provider, p_reference, p_plan_code, p_value_cents,
     upper(p_currency), coalesce(nullif(btrim(p_claimed_by), ''), 'edge'))
  on conflict (provider, reference) do nothing
  returning id into v_id;

  if v_id is not null then
    return jsonb_build_object(
      'claimed', true,
      'already_claimed', false,
      'id', v_id,
      'claimed_at', now()
    );
  end if;

  select * into v_existing
    from public.conversion_claims
   where provider = v_provider and reference = p_reference;

  return jsonb_build_object(
    'claimed', false,
    'already_claimed', true,
    'id', v_existing.id,
    'claimed_at', v_existing.claimed_at,
    'claimed_by', v_existing.claimed_by,
    'business_id', v_existing.business_id
  );
end;
$fn$;

comment on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) is
  'Ads Gate F-02: atomically claim the durable conversion identity (provider, reference). '
  'service_role only — the browser has no path to it. Callers must claim only AFTER '
  'eligibility is established; a blocked conversion must not consume the identity.';

-- ---------------------------------------------------------------------------
-- Reconciliation read: own business only
-- ---------------------------------------------------------------------------
create or replace function public.list_business_conversions(
  p_business_id uuid,
  p_limit       integer default 50
)
returns table (
  id          uuid,
  provider    text,
  reference   text,
  plan_code   text,
  value_cents bigint,
  currency    text,
  claimed_at  timestamptz
)
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  -- The later canonical tenant-RPC closure injects assert_business_access()
  -- before this body. A non-member is denied with SQLSTATE 42501; the caller
  -- never learns whether the target business has conversion records.
  if not exists (
    select 1 from public.get_current_staff() cs where cs.business_id = p_business_id
  ) then
    return;
  end if;

  return query
    select c.id, c.provider, c.reference, c.plan_code, c.value_cents, c.currency, c.claimed_at
      from public.conversion_claims c
     where c.business_id = p_business_id
     order by c.claimed_at desc
     limit greatest(1, least(coalesce(p_limit, 50), 200));
end;
$fn$;

comment on function public.list_business_conversions(uuid, integer) is
  'Ads Gate F-02 reconciliation read: conversions claimed for the caller''s own '
  'business, newest first. Membership-guarded; non-members receive an empty set.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
-- The table is never reachable from a browser session. `998_create_all_missing_tables`
-- blanket-grants table and function privileges to `authenticated`; that runs BEFORE
-- this file, so it does not cover objects created here, but the explicit revokes
-- below keep the intent local to the object. `zzzzzzzzzzzzzzzzzzzzzzzzz_conversion_claim_grants.sql`
-- re-asserts them after every later grant.
revoke all on table public.conversion_claims from public;

do $grants$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on table public.conversion_claims from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on table public.conversion_claims from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant select, insert on table public.conversion_claims to service_role';
  end if;

  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) to service_role';
  end if;

  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant execute on function public.list_business_conversions(uuid, integer) to authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.list_business_conversions(uuid, integer) from anon';
  end if;
end
$grants$;

revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from public;
revoke all on function public.list_business_conversions(uuid, integer) from public;
