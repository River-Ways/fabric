-- Regression: only an active business owner/admin may close a fiscal period.
\set ON_ERROR_STOP on

begin;

delete from public.avenize_fiscal_periods where id = 'c5000000-0000-4000-8000-000000000001';
delete from public.staff where business_id = 'c5000000-0000-4000-8000-000000000001';
delete from public.businesses where id = 'c5000000-0000-4000-8000-000000000001';
delete from public.organizations where id = 'c5000000-0000-4000-8000-000000000002';

insert into public.organizations (id, name)
values ('c5000000-0000-4000-8000-000000000002', 'Fiscal Close Guard Test');

insert into public.businesses (id, name, organization_id, slug)
values ('c5000000-0000-4000-8000-000000000001', 'Fiscal Close Guard Test', 'c5000000-0000-4000-8000-000000000002', 'fiscal-close-guard-test');

insert into auth.users (id, email) values
  ('c5000000-0000-4000-8000-0000000000a1', 'fiscal-member@example.test'),
  ('c5000000-0000-4000-8000-0000000000a2', 'fiscal-owner@example.test')
on conflict (id) do nothing;

insert into public.staff (business_id, user_id, name, email, role, is_active)
values
  ('c5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-0000000000a1', 'Fiscal Member', 'fiscal-member@example.test', 'member', true),
  ('c5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-0000000000a2', 'Fiscal Owner', 'fiscal-owner@example.test', 'owner', true);

insert into public.avenize_fiscal_periods (id, business_id, period_start, period_end, status)
values ('c5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000001', date '2026-01-01', date '2026-12-31', 'open');

-- Negative control: an authenticated ordinary member must not close the period.
select set_config('request.jwt.claims', '{"sub":"c5000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
do $test$
begin
  begin
    perform public.avenize_close_fiscal_period(
      'c5000000-0000-4000-8000-000000000001',
      'c5000000-0000-4000-8000-000000000001'
    );
    raise exception 'FAIL: ordinary member closed a fiscal period';
  exception
    when raise_exception then
      if sqlerrm = 'FAIL: ordinary member closed a fiscal period' then
        raise;
      end if;
      if sqlerrm <> 'Fiscal period close requires an active owner or admin' then
        raise exception 'FAIL: unexpected denial: %', sqlerrm;
      end if;
  end;
end
$test$;
reset role;
reset "request.jwt.claims";

-- Positive control: the active owner can close the same period.
select set_config('request.jwt.claims', '{"sub":"c5000000-0000-4000-8000-0000000000a2","role":"authenticated"}', true);
set local role authenticated;
select public.avenize_close_fiscal_period(
  'c5000000-0000-4000-8000-000000000001',
  'c5000000-0000-4000-8000-000000000001'
);
reset role;
reset "request.jwt.claims";

do $verify$
begin
  if not exists (
    select 1 from public.avenize_fiscal_periods
    where id = 'c5000000-0000-4000-8000-000000000001'
      and status = 'closed'
      and closed_by = 'c5000000-0000-4000-8000-0000000000a2'
      and closed_at is not null
  ) then
    raise exception 'FAIL: owner close did not persist the expected audit fields';
  end if;
  raise notice 'PASS: only an active owner can close a fiscal period';
end
$verify$;

delete from public.avenize_fiscal_periods where id = 'c5000000-0000-4000-8000-000000000001';
delete from public.staff where business_id = 'c5000000-0000-4000-8000-000000000001';
delete from public.businesses where id = 'c5000000-0000-4000-8000-000000000001';
delete from public.organizations where id = 'c5000000-0000-4000-8000-000000000002';
delete from auth.users where id in (
  'c5000000-0000-4000-8000-0000000000a1',
  'c5000000-0000-4000-8000-0000000000a2'
);

commit;
