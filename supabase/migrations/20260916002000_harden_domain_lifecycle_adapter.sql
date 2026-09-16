-- Harden the generic adapter against heterogeneous domain schemas.
-- Some legacy domain tables (notably performance_reviews) do not carry business_id;
-- derive the tenant from their staff/owner relation instead of referencing a missing NEW field.
create or replace function public.sync_business_event_source()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
declare
  v_row jsonb;
  v_old jsonb;
  v_business_id uuid;
  v_source_id uuid;
  v_event_key text;
  v_category text;
  v_title text;
  v_status text;
  v_state text;
  v_old_state text;
  v_owner uuid;
  v_due timestamptz;
  v_instance_id uuid;
  v_meta jsonb;
  v_table text := tg_table_name;
begin
  if tg_op='DELETE' then
    v_old := to_jsonb(old);
    v_source_id := nullif(v_old->>'id','')::uuid;
    v_business_id := nullif(v_old->>'business_id','')::uuid;
    if v_business_id is null then
      v_owner := nullif(coalesce(v_old->>'staff_id',v_old->>'owner_staff_id',v_old->>'assigned_to',v_old->>'assignee_id'),'')::uuid;
      if v_owner is not null then select business_id into v_business_id from public.staff where id=v_owner; end if;
    end if;
    if v_business_id is null or v_source_id is null then return old; end if;
    select b.event_instance_id into v_instance_id from public.business_event_bindings b where b.business_id=v_business_id and b.source_table=v_table and b.source_record_id=v_source_id;
    if v_instance_id is not null then
      update public.business_event_instances set state='cancelled',closed_at=coalesce(closed_at,now()),outcome='source_deleted',updated_at=now() where id=v_instance_id and state not in ('completed','cancelled','rejected','failed','expired','reversed');
      insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,occurred_at,reason,metadata)
      select business_id,id,state,'cancelled',now(),'source_deleted',jsonb_build_object('source_table',v_table,'source_record_id',v_source_id) from public.business_event_instances where id=v_instance_id and state='cancelled' and not exists(select 1 from public.business_event_transitions t where t.event_instance_id=v_instance_id and t.to_state='cancelled' and t.reason='source_deleted');
    end if;
    return old;
  end if;

  v_row := to_jsonb(new);
  v_source_id := nullif(v_row->>'id','')::uuid;
  v_business_id := nullif(v_row->>'business_id','')::uuid;
  v_owner := nullif(coalesce(v_row->>'assignee_id',v_row->>'owner_staff_id',v_row->>'assigned_to',v_row->>'staff_id'),'')::uuid;
  if v_business_id is null and v_owner is not null then select business_id into v_business_id from public.staff where id=v_owner; end if;
  if v_business_id is null or v_source_id is null then return new; end if;

  v_event_key := case v_table
    when 'tasks' then 'task' when 'meetings' then 'meeting' when 'projects' then 'project' when 'leave_requests' then 'leave' when 'leaves' then 'leave' when 'leads' then 'lead' when 'opportunities' then 'opportunity' when 'requests' then 'request' when 'quotes' then 'quote' when 'support_cases' then 'support_case' when 'complaints' then 'complaint' when 'approvals' then 'approval' when 'contracts' then 'contract' when 'customer_onboardings' then 'customer_onboarding' when 'trainings' then 'training' when 'interviews' then 'interview' when 'invoices' then 'invoice' when 'payments' then 'payment' when 'expenses' then 'expense' when 'purchases' then 'purchase' when 'orders' then 'order' when 'refunds' then 'refund' when 'subscriptions' then 'subscription' when 'inventory_movements' then 'inventory_movement' when 'deliveries' then 'delivery' when 'appointments' then 'appointment' when 'campaigns' then 'campaign' when 'follow_ups' then 'follow_up' when 'payroll_runs' then 'payroll_run' when 'performance_reviews' then 'performance_review' else null end;
  if v_event_key is null then return new; end if;

  v_status := coalesce(v_row->>'status',v_row->>'state',v_row->>'stage','');
  v_state := public.lifecycle_normalize_state(v_status);
  v_category := case when v_event_key in ('payment','invoice','expense','purchase','order','refund','inventory_movement') then 'transaction' when v_event_key in ('task','project','lead','opportunity','request','quote','support_case','complaint','approval','contract','customer_onboarding','training','interview','campaign','follow_up','payroll_run','performance_review') then 'workflow' else 'duration' end;
  v_title := coalesce(nullif(v_row->>'title',''),nullif(v_row->>'name',''),nullif(v_row->>'subject',''),initcap(replace(v_event_key,'_',' ')));
  v_due := case when coalesce(v_row->>'due_date',v_row->>'due_at',v_row->>'scheduled_start',v_row->>'date','') ~ '^\\d{4}-\\d{2}-\\d{2}' then (coalesce(v_row->>'due_date',v_row->>'due_at',v_row->>'scheduled_start',v_row->>'date'))::timestamptz else null end;
  v_meta := jsonb_build_object('source_table',v_table,'source_record_id',v_source_id,'source_status',v_status);

  select b.event_instance_id into v_instance_id from public.business_event_bindings b where b.business_id=v_business_id and b.source_table=v_table and b.source_record_id=v_source_id for update;
  if v_instance_id is null then
    insert into public.business_event_instances(business_id,event_key,category,title,state,owner_staff_id,opened_at,due_at,closed_at,outcome,metadata)
    values(v_business_id,v_event_key,v_category,v_title,v_state,v_owner,now(),v_due,case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then now() else null end,case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then v_status else null end,v_meta) returning id into v_instance_id;
    insert into public.business_event_bindings(business_id,event_instance_id,source_table,source_record_id,event_key) values(v_business_id,v_instance_id,v_table,v_source_id,v_event_key);
    insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata) values(v_business_id,v_instance_id,null,v_state,v_owner,now(),jsonb_build_object('source_sync',true,'source_table',v_table,'source_record_id',v_source_id));
  else
    select state into v_old_state from public.business_event_instances where id=v_instance_id for update;
    update public.business_event_instances set title=v_title,state=v_state,owner_staff_id=v_owner,due_at=v_due,closed_at=case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then coalesce(closed_at,now()) else null end,outcome=case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then v_status else null end,metadata=coalesce(metadata,'{}'::jsonb)||v_meta,updated_at=now() where id=v_instance_id;
    if v_old_state is distinct from v_state then insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata) values(v_business_id,v_instance_id,v_old_state,v_state,v_owner,now(),jsonb_build_object('source_sync',true,'source_table',v_table,'source_record_id',v_source_id,'source_status',v_status)); end if;
  end if;
  return new;
exception when others then
  raise warning 'Avenize lifecycle sync skipped for %.%: %',tg_table_name,v_source_id,sqlerrm;
  return new;
end;
$$;
revoke all on function public.sync_business_event_source() from public,anon,authenticated;
