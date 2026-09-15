-- Avenize Universal Event Lifecycle — domain adapters
-- Existing domain records become lifecycle-aware without requiring every module to
-- implement a bespoke event engine. The source domain remains authoritative; the
-- lifecycle layer mirrors its state, ownership, due date and audit history.

create table if not exists public.business_event_bindings (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  event_instance_id uuid not null references public.business_event_instances(id) on delete cascade,
  source_table text not null,
  source_record_id uuid not null,
  event_key text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id, source_table, source_record_id)
);
create index if not exists business_event_bindings_event_idx
  on public.business_event_bindings(event_instance_id);
create index if not exists business_event_bindings_source_idx
  on public.business_event_bindings(source_table, source_record_id);

alter table public.business_event_bindings enable row level security;
revoke all on public.business_event_bindings from anon;
grant select on public.business_event_bindings to authenticated;
drop policy if exists business_event_bindings_select on public.business_event_bindings;
create policy business_event_bindings_select on public.business_event_bindings
for select to authenticated
using (exists (
  select 1 from public.staff me
  where me.user_id=(select auth.uid()) and me.business_id=business_event_bindings.business_id
));

-- Normalise the status vocabulary used by existing modules into the lifecycle
-- vocabulary. Unknown statuses intentionally remain open so the source record is
-- visible to the user instead of silently disappearing from the action layer.
create or replace function public.lifecycle_normalize_state(p_status text)
returns text
language sql immutable
set search_path=''
as $$
  select case lower(coalesce(p_status,''))
    when '' then 'open'
    when 'new' then 'open'
    when 'draft' then 'open'
    when 'todo' then 'open'
    when 'pending' then 'open'
    when 'scheduled' then 'open'
    when 'submitted' then 'open'
    when 'sent' then 'active'
    when 'assigned' then 'active'
    when 'open' then 'open'
    when 'in_progress' then 'active'
    when 'in progress' then 'active'
    when 'processing' then 'active'
    when 'active' then 'active'
    when 'working' then 'active'
    when 'under_review' then 'active'
    when 'review' then 'active'
    when 'approved' then 'completed'
    when 'accepted' then 'completed'
    when 'won' then 'completed'
    when 'converted' then 'completed'
    when 'done' then 'completed'
    when 'completed' then 'completed'
    when 'complete' then 'completed'
    when 'fulfilled' then 'completed'
    when 'paid' then 'completed'
    when 'settled' then 'completed'
    when 'delivered' then 'completed'
    when 'resolved' then 'completed'
    when 'closed' then 'completed'
    when 'returned' then 'reversed'
    when 'reversed' then 'reversed'
    when 'cancelled' then 'cancelled'
    when 'canceled' then 'cancelled'
    when 'withdrawn' then 'cancelled'
    when 'rejected' then 'rejected'
    when 'declined' then 'rejected'
    when 'lost' then 'rejected'
    when 'failed' then 'failed'
    when 'expired' then 'expired'
    when 'paused' then 'paused'
    when 'blocked' then 'blocked'
    else 'open'
  end
$$;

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
  v_closed_at timestamptz;
  v_event_title text;
  v_meta jsonb;
  v_table text := tg_table_name;
begin
  if tg_op='DELETE' then
    v_old := to_jsonb(old);
    v_business_id := nullif(v_old->>'business_id','')::uuid;
    v_source_id := old.id;
    select b.event_instance_id into v_instance_id
    from public.business_event_bindings b
    where b.business_id=v_business_id and b.source_table=v_table and b.source_record_id=v_source_id;
    if v_instance_id is not null then
      update public.business_event_instances
      set state='cancelled', closed_at=coalesce(closed_at,now()), outcome='source_deleted', updated_at=now()
      where id=v_instance_id and state not in ('completed','cancelled','rejected','failed','expired','reversed');
      insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,occurred_at,reason,metadata)
      select business_id,id,state,'cancelled',now(),'source_deleted',jsonb_build_object('source_table',v_table,'source_record_id',v_source_id)
      from public.business_event_instances
      where id=v_instance_id and state='cancelled' and not exists (
        select 1 from public.business_event_transitions t where t.event_instance_id=v_instance_id and t.to_state='cancelled' and t.reason='source_deleted'
      );
    end if;
    return old;
  end if;

  v_row := to_jsonb(new);
  v_business_id := nullif(v_row->>'business_id','')::uuid;
  v_source_id := new.id;
  if v_business_id is null or v_source_id is null then return new; end if;

  v_event_key := case v_table
    when 'tasks' then 'task'
    when 'meetings' then 'meeting'
    when 'projects' then 'project'
    when 'leave_requests' then 'leave'
    when 'leaves' then 'leave'
    when 'leads' then 'lead'
    when 'opportunities' then 'opportunity'
    when 'requests' then 'request'
    when 'quotes' then 'quote'
    when 'support_cases' then 'support_case'
    when 'complaints' then 'complaint'
    when 'approvals' then 'approval'
    when 'contracts' then 'contract'
    when 'customer_onboardings' then 'customer_onboarding'
    when 'trainings' then 'training'
    when 'interviews' then 'interview'
    when 'invoices' then 'invoice'
    when 'payments' then 'payment'
    when 'expenses' then 'expense'
    when 'purchases' then 'purchase'
    when 'orders' then 'order'
    when 'refunds' then 'refund'
    when 'subscriptions' then 'subscription'
    when 'inventory_movements' then 'inventory_movement'
    when 'deliveries' then 'delivery'
    when 'appointments' then 'appointment'
    when 'campaigns' then 'campaign'
    when 'follow_ups' then 'follow_up'
    when 'payroll_runs' then 'payroll_run'
    when 'performance_reviews' then 'performance_review'
    else null
  end;
  if v_event_key is null then return new; end if;

  v_status := coalesce(v_row->>'status', v_row->>'state', v_row->>'stage','');
  v_state := public.lifecycle_normalize_state(v_status);
  v_category := case when v_event_key in ('payment','invoice','expense','purchase','order','refund','inventory_movement') then 'transaction'
                     when v_event_key in ('task','project','lead','opportunity','request','quote','support_case','complaint','approval','contract','customer_onboarding','training','interview','campaign','follow_up','payroll_run','performance_review') then 'workflow'
                     else 'duration' end;
  v_title := coalesce(nullif(v_row->>'title',''),nullif(v_row->>'name',''),nullif(v_row->>'subject',''),initcap(replace(v_event_key,'_',' ')));
  v_owner := nullif(coalesce(v_row->>'assignee_id',v_row->>'owner_staff_id',v_row->>'assigned_to',v_row->>'staff_id',''),'')::uuid;
  v_due := case
    when coalesce(v_row->>'due_date',v_row->>'due_at',v_row->>'scheduled_start',v_row->>'date','') ~ '^\\d{4}-\\d{2}-\\d{2}'
      then (coalesce(v_row->>'due_date',v_row->>'due_at',v_row->>'scheduled_start',v_row->>'date'))::timestamptz
    else null
  end;
  v_closed_at := case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then now() else null end;
  v_meta := jsonb_build_object('source_table',v_table,'source_record_id',v_source_id,'source_status',v_status);

  select b.event_instance_id into v_instance_id
  from public.business_event_bindings b
  where b.business_id=v_business_id and b.source_table=v_table and b.source_record_id=v_source_id
  for update;

  if v_instance_id is null then
    insert into public.business_event_instances(business_id,event_key,category,title,state,owner_staff_id,opened_at,due_at,closed_at,outcome,metadata)
    values(v_business_id,v_event_key,v_category,v_title,v_state,v_owner,now(),v_due,v_closed_at,
      case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then v_status else null end,v_meta)
    returning id into v_instance_id;
    insert into public.business_event_bindings(business_id,event_instance_id,source_table,source_record_id,event_key)
    values(v_business_id,v_instance_id,v_table,v_source_id,v_event_key);
    insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
    values(v_business_id,v_instance_id,null,v_state,v_owner,now(),jsonb_build_object('source_sync',true,'source_table',v_table,'source_record_id',v_source_id));
  else
    select state into v_old_state from public.business_event_instances where id=v_instance_id for update;
    update public.business_event_instances
    set title=v_title, state=v_state, owner_staff_id=v_owner, due_at=v_due,
        closed_at=case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then coalesce(closed_at,now()) else null end,
        outcome=case when v_state in ('completed','cancelled','rejected','failed','expired','reversed') then v_status else null end,
        metadata=coalesce(metadata,'{}'::jsonb) || v_meta, updated_at=now()
    where id=v_instance_id;
    if v_old_state is distinct from v_state then
      insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
      values(v_business_id,v_instance_id,v_old_state,v_state,v_owner,now(),jsonb_build_object('source_sync',true,'source_table',v_table,'source_record_id',v_source_id,'source_status',v_status));
    end if;
  end if;
  return new;
exception when others then
  -- Lifecycle mirroring must never prevent the authoritative domain write.
  raise warning 'Avenize lifecycle sync skipped for %.%: %',tg_table_name,new.id,sqlerrm;
  return new;
end;
$$;

-- Attach adapters only when the corresponding table exists. This makes the
-- migration safe across businesses that have enabled different product areas.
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
      execute format('drop trigger if exists avenize_lifecycle_sync on public.%I',t);
      execute format('create trigger avenize_lifecycle_sync after insert or update or delete on public.%I for each row execute function public.sync_business_event_source()',t);
    end if;
  end loop;
end $$;

-- Realtime makes the Action Center update immediately after a domain action.
do $$
begin
  begin alter publication supabase_realtime add table public.business_event_bindings; exception when duplicate_object then null; end;
end $$;

notify pgrst,'reload schema';
