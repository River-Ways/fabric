-- Avenize security boundary: client writes may not mass-assign system-owned
-- lifecycle fields or timestamps on these operational tables.
-- Tenant ownership remains enforced by the table RLS policies; this trigger
-- closes the separate privilege-escalation surface created by object spreads.

create or replace function public.enforce_operational_insert_boundary()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_table_name = 'issues' then
    new.status := 'open';
    new.created_at := now();
  elsif tg_table_name = 'standard_procedures' then
    new.status := 'draft';
    new.created_at := now();
  elsif tg_table_name = 'process_workflows' then
    new.is_active := true;
    new.created_at := now();
  elsif tg_table_name = 'compliance_items' then
    new.status := 'pending';
    new.created_at := now();
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_operational_insert_boundary() from public;
grant execute on function public.enforce_operational_insert_boundary() to authenticated;

drop trigger if exists issues_operational_insert_boundary on public.issues;
create trigger issues_operational_insert_boundary
before insert on public.issues
for each row execute function public.enforce_operational_insert_boundary();

drop trigger if exists standard_procedures_operational_insert_boundary on public.standard_procedures;
create trigger standard_procedures_operational_insert_boundary
before insert on public.standard_procedures
for each row execute function public.enforce_operational_insert_boundary();

drop trigger if exists process_workflows_operational_insert_boundary on public.process_workflows;
create trigger process_workflows_operational_insert_boundary
before insert on public.process_workflows
for each row execute function public.enforce_operational_insert_boundary();

drop trigger if exists compliance_items_operational_insert_boundary on public.compliance_items;
create trigger compliance_items_operational_insert_boundary
before insert on public.compliance_items
for each row execute function public.enforce_operational_insert_boundary();

comment on function public.enforce_operational_insert_boundary() is
  'Security boundary: prevents client mass-assignment of lifecycle and timestamp fields on operational inserts.';
