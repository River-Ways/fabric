-- Marketplace and commercial add-on entitlements are platform-owned state.
--
-- The original commercial marketplace migration granted authenticated users
-- INSERT/UPDATE/DELETE and added an owner/admin FOR ALL policy on
-- business_product_entitlements. That lets a business administrator write an
-- active entitlement directly, bypassing payment verification and the
-- platform's entitlement issuer. The browser only needs SELECT; trusted
-- payment/webhook services own entitlement writes.
--
-- This closure sorts after the repository's blanket table grants so the
-- server-owned rule survives a complete migration replay.

do $$
begin
  if to_regclass('public.business_product_entitlements') is not null then
    execute 'drop policy if exists business_product_entitlements_manage on public.business_product_entitlements';
    execute 'revoke all on table public.business_product_entitlements from public, anon, authenticated';
    execute 'grant select on table public.business_product_entitlements to authenticated';
    execute 'grant all on table public.business_product_entitlements to service_role';
  end if;
end $$;

do $$
begin
  if to_regclass('public.business_product_entitlements') is not null then
    if has_table_privilege('authenticated', 'public.business_product_entitlements', 'INSERT')
      or has_table_privilege('authenticated', 'public.business_product_entitlements', 'UPDATE')
      or has_table_privilege('authenticated', 'public.business_product_entitlements', 'DELETE') then
      raise exception 'FAIL: authenticated retains write access to server-owned commercial entitlements';
    end if;
    if has_table_privilege('anon', 'public.business_product_entitlements', 'SELECT')
      or has_table_privilege('anon', 'public.business_product_entitlements', 'INSERT')
      or has_table_privilege('anon', 'public.business_product_entitlements', 'UPDATE')
      or has_table_privilege('anon', 'public.business_product_entitlements', 'DELETE') then
      raise exception 'FAIL: anon retains access to commercial entitlements';
    end if;
    if not has_table_privilege('authenticated', 'public.business_product_entitlements', 'SELECT') then
      raise exception 'FAIL: authenticated lost required membership-scoped entitlement reads';
    end if;
    if not has_table_privilege('service_role', 'public.business_product_entitlements', 'UPDATE') then
      raise exception 'FAIL: service_role lost commercial entitlement write access';
    end if;
    if exists (
      select 1 from pg_policies
      where schemaname = 'public'
        and tablename = 'business_product_entitlements'
        and policyname = 'business_product_entitlements_manage'
    ) then
      raise exception 'FAIL: direct owner/admin entitlement-management policy remains';
    end if;
  end if;
end $$;
