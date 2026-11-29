-- Commercial monetization foundation: value-based add-ons, regional prices,
-- marketplace entitlements, and transaction fee schedules.
-- Marketplace remains OFF by default; pricing is configurable and server-owned.

create table if not exists public.commercial_products (
  product_code text primary key,
  product_type text not null check (product_type in ('subscription_addon','usage','transaction')),
  display_name text not null,
  description text not null,
  feature_key text,
  is_sellable boolean not null default false,
  is_public boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.commercial_prices (
  id uuid primary key default gen_random_uuid(),
  product_code text not null references public.commercial_products(product_code) on delete cascade,
  currency text not null check (currency = upper(currency) and length(currency) = 3),
  billing_cycle text not null check (billing_cycle in ('monthly','yearly','one_time')),
  amount_minor bigint not null check (amount_minor >= 0),
  future_amount_minor bigint check (future_amount_minor is null or future_amount_minor >= 0),
  effective_at timestamptz,
  region_code text,
  is_sellable boolean not null default false,
  price_locked boolean not null default true,
  provider text,
  provider_price_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- AVZ-26 A4: region_code is nullable and PostgreSQL treats NULLs as
  -- distinct in a plain UNIQUE, so the seed's ON CONFLICT
  -- (product_code,currency,billing_cycle,region_code) never matched and
  -- replayed the price list on every pass (7 rows -> 14 -> 21).
  -- NULLS NOT DISTINCT (PostgreSQL 15+) makes the conflict target
  -- actually fire for the region-less prices. A business may sell one
  -- product per currency and billing cycle with no region.
  unique nulls not distinct (product_code,currency,billing_cycle,region_code)
);

create table if not exists public.business_product_entitlements (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  product_code text not null references public.commercial_products(product_code) on delete restrict,
  status text not null default 'active' check (status in ('active','past_due','cancelled','expired','paused')),
  billing_cycle text not null check (billing_cycle in ('monthly','yearly','one_time')),
  amount_minor bigint not null check (amount_minor >= 0),
  currency text not null check (currency = upper(currency) and length(currency) = 3),
  price_locked boolean not null default true,
  provider text,
  provider_reference text,
  started_at timestamptz not null default now(),
  current_period_end timestamptz,
  cancelled_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(business_id,product_code)
);

-- Catalog of sellable platform features. This file seeds it below (the
-- marketplace/Pulse/Country-Intelligence rows) but never created it, so the
-- seed aborted and the whole migration — including can_access_marketplace and
-- the marketplace RLS policies — never applied on a fresh chain. Columns match
-- the seed's insert list.
create table if not exists public.platform_feature_catalog (
  feature_key text primary key,
  feature_name text not null,
  category text not null,
  description text,
  is_marketable boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.platform_feature_catalog enable row level security;

-- Platform catalog: readable (it is marketing/entitlement metadata, not tenant
-- data), writable only through the service role.
drop policy if exists platform_feature_catalog_read on public.platform_feature_catalog;
create policy platform_feature_catalog_read on public.platform_feature_catalog
  for select to anon, authenticated using (true);

create table if not exists public.marketplace_fee_schedules (
  id uuid primary key default gen_random_uuid(),
  fee_code text not null unique,
  currency text not null check (currency = upper(currency) and length(currency) = 3),
  min_transaction_minor bigint not null default 0 check (min_transaction_minor >= 0),
  max_transaction_minor bigint,
  percentage_bps integer not null check (percentage_bps >= 0 and percentage_bps <= 1000),
  fixed_fee_minor bigint not null default 0 check (fixed_fee_minor >= 0),
  active boolean not null default false,
  effective_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (max_transaction_minor is null or max_transaction_minor >= min_transaction_minor)
);

alter table public.commercial_products enable row level security;
alter table public.commercial_prices enable row level security;
alter table public.business_product_entitlements enable row level security;
alter table public.marketplace_fee_schedules enable row level security;

drop policy if exists commercial_products_read on public.commercial_products;
create policy commercial_products_read on public.commercial_products
  for select to authenticated using (is_public or is_sellable);

drop policy if exists commercial_prices_read on public.commercial_prices;
create policy commercial_prices_read on public.commercial_prices
  for select to authenticated using (
    exists (
      select 1 from public.commercial_products p
      where p.product_code = commercial_prices.product_code
        and (p.is_public or p.is_sellable)
    )
  );

drop policy if exists business_product_entitlements_read on public.business_product_entitlements;
create policy business_product_entitlements_read on public.business_product_entitlements
  for select to authenticated using (
    exists (
      select 1 from public.staff s
      where s.business_id = business_product_entitlements.business_id
        and s.user_id = (select auth.uid())
    )
  );

drop policy if exists business_product_entitlements_manage on public.business_product_entitlements;
create policy business_product_entitlements_manage on public.business_product_entitlements
  for all to authenticated
  using (
    exists (
      select 1 from public.staff s
      where s.business_id = business_product_entitlements.business_id
        and s.user_id = (select auth.uid())
        and s.role in ('owner','admin')
    )
  )
  with check (
    exists (
      select 1 from public.staff s
      where s.business_id = business_product_entitlements.business_id
        and s.user_id = (select auth.uid())
        and s.role in ('owner','admin')
    )
  );

drop policy if exists marketplace_fee_schedules_read on public.marketplace_fee_schedules;
create policy marketplace_fee_schedules_read on public.marketplace_fee_schedules
  for select to authenticated using (active = true);

revoke all on public.commercial_products from anon, authenticated;
revoke all on public.commercial_prices from anon, authenticated;
revoke all on public.business_product_entitlements from anon, authenticated;
revoke all on public.marketplace_fee_schedules from anon, authenticated;
grant select on public.commercial_products to authenticated;
grant select on public.commercial_prices to authenticated;
grant select on public.business_product_entitlements to authenticated;
grant select,insert,update,delete on public.business_product_entitlements to authenticated;
grant select on public.marketplace_fee_schedules to authenticated;

insert into public.commercial_products
(product_code,product_type,display_name,description,feature_key,is_sellable,is_public)
values
('marketplace_access','subscription_addon','Marketplace Access',
 'Access to verified providers, business opportunity matching, sourcing and marketplace discovery.',
 'marketplace_access',true,false),
('marketplace_pro','subscription_addon','Marketplace Pro',
 'Advanced market matching, sourcing intelligence, priority opportunities and deeper country-market workflows.',
 'marketplace_pro',true,false),
('pulse','subscription_addon','Avenize Pulse',
 'External market, currency and business-condition intelligence connected to the customer business context.',
 'pulse',true,false),
('country_market_intelligence','usage','Country-to-Country Intelligence',
 'Deep country comparison, market-gap and opportunity analysis using business context plus attributed external evidence.',
 'country_market_intelligence',true,false)
on conflict (product_code) do update set
 display_name=excluded.display_name,
 description=excluded.description,
 feature_key=excluded.feature_key,
 is_sellable=excluded.is_sellable,
 updated_at=now()
where not (commercial_products.display_name is not distinct from (excluded.display_name) and commercial_products.description is not distinct from (excluded.description) and commercial_products.feature_key is not distinct from (excluded.feature_key) and commercial_products.is_sellable is not distinct from (excluded.is_sellable));

insert into public.commercial_prices
(product_code,currency,billing_cycle,amount_minor,future_amount_minor,effective_at,region_code,is_sellable,price_locked)
values
('marketplace_access','USD','monthly',14900,19900,null,null,true,true),
('marketplace_access','USD','yearly',149000,199000,null,null,true,true),
('marketplace_pro','USD','monthly',39900,49900,null,null,true,true),
('marketplace_pro','USD','yearly',399000,499000,null,null,true,true),
('pulse','USD','monthly',14900,19900,null,null,true,true),
('pulse','USD','yearly',149000,199000,null,null,true,true),
('country_market_intelligence','USD','one_time',9900,14900,null,null,true,true)
on conflict (product_code,currency,billing_cycle,region_code) do update set
 amount_minor=excluded.amount_minor,
 future_amount_minor=excluded.future_amount_minor,
 is_sellable=excluded.is_sellable,
 updated_at=now()
where not (commercial_prices.amount_minor is not distinct from (excluded.amount_minor) and commercial_prices.future_amount_minor is not distinct from (excluded.future_amount_minor) and commercial_prices.is_sellable is not distinct from (excluded.is_sellable));

insert into public.marketplace_fee_schedules
(fee_code,currency,min_transaction_minor,max_transaction_minor,percentage_bps,fixed_fee_minor,active)
values
('standard_usd','USD',0,null,300,0,false),
('high_value_usd','USD',10000000,null,200,0,false)
on conflict (fee_code) do update set
 percentage_bps=excluded.percentage_bps,
 fixed_fee_minor=excluded.fixed_fee_minor,
 updated_at=now()
where not (marketplace_fee_schedules.percentage_bps is not distinct from (excluded.percentage_bps) and marketplace_fee_schedules.fixed_fee_minor is not distinct from (excluded.fixed_fee_minor));

insert into public.feature_flags
(key,name,enabled_for_beta,enabled_globally,rollout_percentage,business_id)
select 'marketplace_enabled','Marketplace — controlled launch',false,false,0,null
where not exists (select 1 from public.feature_flags where key='marketplace_enabled' and business_id is null);

insert into public.platform_feature_catalog(feature_key,feature_name,category,description,is_marketable)
values
('marketplace_access','Marketplace Access','commercial','Verified provider discovery, matching and sourcing.',true),
('marketplace_pro','Marketplace Pro','commercial','Advanced matching, sourcing and market intelligence.',true),
('pulse','Avenize Pulse','intelligence','External market and currency intelligence connected to business context.',true),
('country_market_intelligence','Country-to-Country Intelligence','intelligence','Country market comparison, gaps and opportunities grounded in evidence.',true)
on conflict (feature_key) do update set
 feature_name=excluded.feature_name,
 category=excluded.category,
 description=excluded.description,
 is_marketable=excluded.is_marketable,
 updated_at=now()
where not (platform_feature_catalog.feature_name is not distinct from (excluded.feature_name) and platform_feature_catalog.category is not distinct from (excluded.category) and platform_feature_catalog.description is not distinct from (excluded.description) and platform_feature_catalog.is_marketable is not distinct from (excluded.is_marketable));

create or replace function public.can_access_marketplace(p_business_id uuid, p_product_code text default 'marketplace_access')
returns boolean
language sql stable security invoker
set search_path = ''
as $$
  select exists (
    select 1
    from public.staff s
    join public.business_product_entitlements e on e.business_id=s.business_id
    where s.user_id=(select auth.uid())
      and s.business_id=p_business_id
      and s.active=true
      and e.product_code=p_product_code
      and e.status='active'
      and (
        exists (
          select 1 from public.feature_flags f
          where f.key='marketplace_enabled'
            and f.business_id is null
            and f.enabled_globally=true
        )
        or exists (
          select 1 from public.feature_flags f
          where f.key='marketplace_enabled'
            and f.business_id=p_business_id
            and (f.enabled_globally=true or f.enabled_for_beta=true)
            and f.rollout_percentage > 0
        )
      )
  );
$$;

revoke all on function public.can_access_marketplace(uuid,text) from public, anon;
grant execute on function public.can_access_marketplace(uuid,text) to authenticated;
