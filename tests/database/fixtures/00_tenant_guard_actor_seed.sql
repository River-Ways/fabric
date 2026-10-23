-- Minimal seed fixture for suites that exercise a server-side (JWT-less) caller.
--
-- 52_tenant_guard_injection_scope GROUP 5 reproduces the `paddle-webhook` shape:
-- a `service_role` session with no JWT subject invoking
-- `apply_verified_paddle_lifecycle`. That RPC validates its arguments, so the
-- suite first reads a real `business_id` from `public.staff`. The migrations seed
-- no staff, so the lookup returned NULL and the function raised 22023
-- ('Invalid Paddle lifecycle event arguments') before the authorization
-- boundary was ever reached -- the suite failed on its fixture, not its subject.
--
-- One organization, one business, one active staff member. Deliberately minimal:
-- this exists to make the webhook-path assertion reachable, not to model a
-- realistic tenant.
begin;

insert into auth.users (id, email)
values ('c0000000-0000-4000-8000-0000000000f1', 'fixture.staff@example.test')
on conflict (id) do nothing;

insert into public.organizations (id, name, country_code, default_currency_code)
values ('a0000000-0000-4000-8000-0000000000f1', 'Fixture Organization', 'NG', 'NGN')
on conflict (id) do nothing;

insert into public.businesses (id, name, base_currency, organization_id, entity_type)
values ('b0000000-0000-4000-8000-0000000000f1', 'Fixture Business', 'NGN',
        'a0000000-0000-4000-8000-0000000000f1', 'company')
on conflict (id) do nothing;

insert into public.staff (id, business_id, user_id, name, email, role, is_active)
values ('50000000-0000-4000-8000-0000000000f1',
        'b0000000-0000-4000-8000-0000000000f1',
        'c0000000-0000-4000-8000-0000000000f1',
        'Fixture Staff', 'fixture.staff@example.test', 'owner', true)
on conflict (id) do nothing;

commit;
