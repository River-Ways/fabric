-- Canonical transaction/event wiring: extend existing event bus and audit trail at authoritative write points.
-- No parallel business tables are introduced; triggers compose with existing primitives.

create or replace function public.emit_canonical_transaction_event()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, auth, pg_temp
as $function$
declare
  v_row jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_old jsonb := case when tg_op = 'INSERT' then null else to_jsonb(old) end;
  v_business_id uuid;
  v_id uuid;
  v_event text;
  v_entity text;
  v_status text;
  v_old_status text;
  v_payload jsonb;
begin
  v_business_id := nullif(v_row->>'business_id','')::uuid;
  v_id := nullif(v_row->>'id','')::uuid;
  if v_business_id is null or v_id is null then return coalesce(new, old); end if;

  v_entity := case tg_table_name
    when 'leads' then 'lead'
    when 'lead_requests' then 'request'
    when 'quotes' then 'quote'
    when 'sales_orders' then 'order'
    when 'payroll_runs' then 'payroll_run'
    when 'staff' then 'staff'
    when 'projects' then 'project'
    when 'tasks' then 'task'
    else tg_table_name
  end;
  v_status := lower(coalesce(v_row->>'status',''));
  v_old_status := lower(coalesce(v_old->>'status',''));
  v_payload := jsonb_build_object('table',tg_table_name,'status',nullif(v_status,''),'previous_status',nullif(v_old_status,''),'id',v_id,'occurred_at',now());

  if tg_table_name = 'sales_orders' and (tg_op='INSERT' or v_status is distinct from v_old_status) and v_status='confirmed' then
    v_event := 'DealWon';
  elsif tg_table_name = 'staff' and tg_op='INSERT' then
    v_event := 'EmployeeJoined';
  elsif tg_table_name = 'payroll_runs' and (tg_op='INSERT' or v_status is distinct from v_old_status) and v_status in ('due','approved','ready') then
    v_event := 'PayrollDue';
  elsif tg_table_name = 'tasks' and tg_op='UPDATE' and v_status in ('completed','done') and v_old_status not in ('completed','done') then
    v_event := 'TaskCompleted';
  elsif tg_table_name = 'projects' and tg_op='UPDATE' and v_status in ('delayed','at_risk') and v_old_status not in ('delayed','at_risk') then
    v_event := 'ProjectDelayed';
  end if;

  if v_event is not null and exists (select 1 from public.business_os_event_contracts where event_type=v_event) then
    perform public.emit_business_event(v_business_id,v_event,v_entity,v_id,v_payload,'[]'::jsonb,'canonical_transaction_trigger',null,null,null);
  end if;
  return coalesce(new, old);
exception when others then
  -- Telemetry must never make the originating business transaction fail.
  return coalesce(new, old);
end;
$function$;

-- Lifecycle events at canonical write points where equivalent triggers do not already exist.
drop trigger if exists evt_canonical_leads on public.leads;
create trigger evt_canonical_leads after insert or update of status on public.leads for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_lead_requests on public.lead_requests;
create trigger evt_canonical_lead_requests after insert or update of status on public.lead_requests for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_quotes on public.quotes;
create trigger evt_canonical_quotes after insert or update of status on public.quotes for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_sales_orders on public.sales_orders;
create trigger evt_canonical_sales_orders after insert or update of status on public.sales_orders for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_staff on public.staff;
create trigger evt_canonical_staff after insert on public.staff for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_payroll_runs on public.payroll_runs;
create trigger evt_canonical_payroll_runs after insert or update of status on public.payroll_runs for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_tasks on public.tasks;
create trigger evt_canonical_tasks after update of status on public.tasks for each row execute function public.emit_canonical_transaction_event();
drop trigger if exists evt_canonical_projects on public.projects;
create trigger evt_canonical_projects after update of status on public.projects for each row execute function public.emit_canonical_transaction_event();

-- Ensure core transaction surfaces produce row-level audit evidence.
do $do$
declare t text;
begin
  foreach t in array array['leads','lead_requests','quotes','sales_orders','requisitions','purchase_orders','goods_receipts','payroll_records','projects','tasks','resource_allocations'] loop
    execute format('drop trigger if exists audit_canonical_%I on public.%I',t,t);
    execute format('create trigger audit_canonical_%I after insert or update or delete on public.%I for each row execute function public.audit_row_change(%L)',t,t,t);
  end loop;
end
$do$;

comment on function public.emit_canonical_transaction_event() is 'Canonical lifecycle bridge into the existing business event bus. Non-blocking by design.';