-- Minimal seed fixture for suites that assert across organization boundaries.
--
-- 05_global_business_structure_integrity asserts that a cross-organization
-- legal-entity link is rejected. That assertion needs at least two
-- organizations to be meaningful, and the migrations seed none, so the suite
-- aborted with "Need at least two organizations" before testing anything.
--
-- Two organizations, one business each. Deliberately minimal: this exists to
-- make the isolation checks reachable, not to model a realistic tenant.
begin;

insert into public.organizations (id, name, country_code, default_currency_code)
values
  ('a0000000-0000-4000-8000-000000000001', 'Fixture Organization A', 'NG', 'NGN'),
  ('a0000000-0000-4000-8000-000000000002', 'Fixture Organization B', 'NG', 'NGN')
on conflict (id) do nothing;

insert into public.businesses (id, name, base_currency, organization_id, entity_type)
values
  ('b0000000-0000-4000-8000-000000000001', 'Fixture Business A', 'NGN',
   'a0000000-0000-4000-8000-000000000001', 'company'),
  ('b0000000-0000-4000-8000-000000000002', 'Fixture Business B', 'NGN',
   'a0000000-0000-4000-8000-000000000002', 'company')
on conflict (id) do nothing;

commit;
