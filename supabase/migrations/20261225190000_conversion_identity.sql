-- Historical migration restored from the production migration ledger:
-- version 20261225190000, name conversion_identity.
-- The production database already records this version as applied.

create table public.conversion_claims (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  provider text not null,
  reference text not null,
  plan_code text,
  value_cents bigint not null,
  currency text not null,
  claimed_by text not null default 'edge',
  claimed_at timestamptz not null default now(),
  constraint conversion_claims_currency_check check (length(currency) >= 3 and length(currency) <= 3),
  constraint conversion_claims_provider_case check (provider = lower(provider)),
  constraint conversion_claims_provider_check check (provider = any (array['paystack'::text, 'paddle'::text])),
  constraint conversion_claims_reference_check check (length(reference) >= 1 and length(reference) <= 200),
  constraint conversion_claims_value_check check (value_cents > 0),
  constraint conversion_claims_identity_key unique (provider, reference)
);

create index idx_conversion_claims_business_claimed
  on public.conversion_claims (business_id, claimed_at desc);

alter table public.conversion_claims enable row level security;
revoke all on table public.conversion_claims from public, anon, authenticated;
grant all on table public.conversion_claims to service_role;

CREATE OR REPLACE FUNCTION public.claim_purchase_conversion(p_business_id uuid, p_provider text, p_reference text, p_plan_code text, p_value_cents bigint, p_currency text, p_claimed_by text DEFAULT 'edge'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;declare
  v_provider text := lower(coalesce(p_provider, ''));
  v_id uuid;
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
$function$;

revoke all on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) from public, anon, authenticated;
grant execute on function public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text) to service_role;
