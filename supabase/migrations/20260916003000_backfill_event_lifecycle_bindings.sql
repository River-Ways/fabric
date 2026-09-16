-- Existing domain records must enter the lifecycle layer immediately when the
-- protocol is enabled; future writes are handled by the adapters themselves.
do $$
declare
  t text;
  tables text[] := array[
    'tasks','meetings','projects','leave_requests','leaves','leads','opportunities',
    'requests','quotes','support_cases','complaints','approvals','contracts',
    'customer_onboardings','trainings','interviews','invoices','payments','expenses',
    'purchases','orders','refunds','subscriptions','inventory_movements','deliveries',
    'appointments','campaigns','follow_ups','payroll_runs','performance_reviews'
  ];
begin
  foreach t in array tables loop
    if to_regclass('public.'||t) is not null then
      execute format('update public.%I set id=id',t);
    end if;
  end loop;
end $$;

notify pgrst,'reload schema';
