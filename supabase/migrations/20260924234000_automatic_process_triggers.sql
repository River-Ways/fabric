-- Automatic reusable-process execution: event triggers, schedules, retries and
-- dead-letter recovery for the governed process executor.

alter table public.workflows
  add column if not exists schedule_interval_minutes integer,
  add column if not exists next_run_at timestamptz,
  add column if not exists last_scheduled_at timestamptz;

alter table public.workflow_runs
  add column if not exists retry_count integer not null default 0,
  add column if not exists max_retries integer not null default 3,
  add column if not exists next_retry_at timestamptz,
  add column if not exists dead_lettered boolean not null default false,
  add column if not exists last_attempted_at timestamptz;

-- Rename is only valid the first time. On re-apply the core already exists, so
-- guard it — otherwise the whole file aborts and the rest of the hardening never
-- re-runs (this file is replayed by the idempotency gate).
do $$
begin
  if to_regprocedure('public.execute_business_workflow_core(uuid,uuid,jsonb)') is null then
    alter function public.execute_business_workflow(uuid,uuid,jsonb)
      rename to execute_business_workflow_core;
  end if;
end $$;

create or replace function public.execute_business_workflow_core(
  p_workflow_id uuid, p_actor_staff_id uuid default null, p_input jsonb default '{}'::jsonb
) returns uuid
language plpgsql security definer
set search_path = public, extensions, pg_temp
as $$
declare
  w record; actor record; run_id uuid; step jsonb; cfg jsonb;
  step_results jsonb := '[]'::jsonb; step_status text; waiting boolean := false;
  idx integer := 0; target_staff uuid; doc_id uuid; channel_id uuid;
  idempotency text; existing_run uuid;
begin
  select * into w from public.workflows where id=p_workflow_id;
  if not found then raise exception 'Workflow not found'; end if;

  select s.id,s.user_id,s.business_id,s.is_active into actor
  from public.staff s
  where s.business_id=w.business_id and s.is_active=true
    and (p_actor_staff_id is null or s.id=p_actor_staff_id)
  order by case when s.role in ('owner','admin') then 0 else 1 end,s.id limit 1;
  if not found then raise exception 'No active staff actor is available for this workflow'; end if;

  idempotency:=nullif(p_input->>'idempotency_key','');
  if idempotency is not null then
    perform pg_advisory_xact_lock(hashtext(w.id::text||'|'||idempotency));
    select id into existing_run from public.workflow_runs
    where workflow_id=w.id and input_data->>'idempotency_key'=idempotency
      and status in ('running','waiting','completed')
    order by started_at desc limit 1;
    if existing_run is not null then return existing_run; end if;
  end if;

  insert into public.workflow_runs(workflow_id,status,input_data,output_data,started_at,
    retry_count,max_retries,last_attempted_at)
  values(w.id,'running',
    coalesce(p_input,'{}'::jsonb)||jsonb_build_object(
      'actor_staff_id',actor.id,'idempotency_key',idempotency),
    '{}'::jsonb,now(),
    greatest(coalesce((p_input->>'retry_count')::integer,0),0),
    greatest(coalesce((p_input->>'max_retries')::integer,3),0),now())
  returning id into run_id;

  begin
    for step in select value from jsonb_array_elements(coalesce(w.steps,'[]'::jsonb))
    loop
      idx:=idx+1; cfg:=coalesce(step->'config','{}'::jsonb);

      if coalesce(step->>'type','action')='delay' then
        waiting:=true;
        step_results:=step_results||jsonb_build_array(
          jsonb_build_object('step',coalesce(step->>'id',idx::text),'status','waiting'));
        exit;
      end if;

      if coalesce(step->>'type','action')<>'action' then
        step_results:=step_results||jsonb_build_array(
          jsonb_build_object('step',coalesce(step->>'id',idx::text),'status','skipped'));
        continue;
      end if;

      case cfg->>'action_type'
        when 'create_task' then
          target_staff:=nullif(cfg->>'assignee_id','')::uuid;
          insert into public.tasks(business_id,title,description,status,priority,assignee_id,due_date,created_by)
          values(w.business_id,coalesce(cfg->>'title',w.name||' — process task'),
            nullif(cfg->>'description',''),'todo',coalesce(cfg->>'priority','medium'),
            target_staff,now()+make_interval(hours=>greatest(coalesce(nullif(cfg->>'due_hours','')::integer,24),1)),
            actor.id);
          step_status:='completed';

        when 'send_notification' then
          target_staff:=coalesce(nullif(cfg->>'staff_id','')::uuid,actor.id);
          insert into public.notifications(business_id,staff_id,user_id,type,title,message,source_type,source_id,read,is_read)
          select w.business_id,target_staff,s.user_id,'process',coalesce(cfg->>'title',w.name),
            coalesce(cfg->>'message','A business process needs your attention.'),
            'workflow',w.id,false,false
          from public.staff s where s.id=target_staff and s.business_id=w.business_id and s.is_active=true;
          step_status:='completed';

        when 'send_message' then
          channel_id:=nullif(cfg->>'channel_id','')::uuid;
          if channel_id is null then raise exception 'Message step requires a conversation'; end if;
          if not exists(select 1 from public.channel_members cm where cm.channel_id=channel_id and cm.staff_id=actor.id)
            then raise exception 'Workflow actor is not a member of the selected conversation'; end if;
          insert into public.messages(channel_id,sender_id,content,message_type)
          values(channel_id,actor.id,coalesce(cfg->>'message',w.name),'text');
          step_status:='completed';

        when 'share_document' then
          channel_id:=nullif(cfg->>'channel_id','')::uuid;
          doc_id:=nullif(cfg->>'document_id','')::uuid;
          if channel_id is null or doc_id is null then
            raise exception 'Document sharing requires a document and conversation'; end if;
          if not exists(select 1 from public.documents d where d.id=doc_id and d.business_id=w.business_id)
            then raise exception 'Selected document does not belong to this business'; end if;
          if not exists(select 1 from public.channel_members cm where cm.channel_id=channel_id and cm.staff_id=actor.id)
            then raise exception 'Workflow actor is not a member of the selected conversation'; end if;
          insert into public.messages(channel_id,sender_id,content,message_type,shared_document_id,
            shared_document_access,shared_document_expires_at)
          values(channel_id,actor.id,coalesce(cfg->>'message','Shared a business document with you.'),
            'file',doc_id,coalesce(cfg->>'access','view'),
            case when nullif(cfg->>'expires_hours','') is null then null
              else now()+make_interval(hours=>greatest((cfg->>'expires_hours')::integer,1)) end);
          step_status:='completed';

        else raise exception 'Unsupported workflow action: %',coalesce(cfg->>'action_type','(none)');
      end case;

      step_results:=step_results||jsonb_build_array(
        jsonb_build_object('step',coalesce(step->>'id',idx::text),'status',step_status));
    end loop;

    update public.workflow_runs
    set status=case when waiting then 'waiting' else 'completed' end,
      output_data=jsonb_build_object('steps',step_results),
      completed_at=case when waiting then null else now() end,next_retry_at=null
    where id=run_id;

    update public.workflows set run_count=coalesce(run_count,0)+1,last_run_at=now(),
      last_error=null,updated_at=now() where id=w.id;
    return run_id;

  exception when others then
    update public.workflow_runs set status='failed',error_message=sqlerrm,
      output_data=jsonb_build_object('steps',step_results),completed_at=now(),
      next_retry_at=case
        when greatest(coalesce((p_input->>'retry_count')::integer,0),0) <
             greatest(coalesce((p_input->>'max_retries')::integer,3),0)
        then now()+make_interval(mins=>
          power(2,greatest(coalesce((p_input->>'retry_count')::integer,0),0))::integer*5)
        else null end,
      dead_lettered=greatest(coalesce((p_input->>'retry_count')::integer,0),0)>=
                    greatest(coalesce((p_input->>'max_retries')::integer,3),0)
    where id=run_id;
    update public.workflows set last_error=sqlerrm,updated_at=now() where id=w.id;
    return run_id;
  end;
end;
$$;

revoke all on function public.execute_business_workflow_core(uuid,uuid,jsonb) from public,anon,authenticated;

create or replace function public.execute_business_workflow(
  p_workflow_id uuid,p_actor_staff_id uuid default null,p_input jsonb default '{}'::jsonb
) returns uuid language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare actor_id uuid;
begin
  select s.id into actor_id from public.staff s
  where s.id=coalesce(p_actor_staff_id,s.id) and s.user_id=(select auth.uid()) and s.is_active=true limit 1;
  if actor_id is null then raise exception 'You do not have access to run this workflow'; end if;
  return public.execute_business_workflow_core(p_workflow_id,actor_id,p_input);
end;
$$;

revoke all on function public.execute_business_workflow(uuid,uuid,jsonb) from public,anon;
grant execute on function public.execute_business_workflow(uuid,uuid,jsonb) to authenticated;

create or replace function public.run_workflows_for_business_event(p_event_id uuid)
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare ev record; w record; actor_id uuid; run_id uuid; event_key text;
begin
  select * into ev from public.business_events where id=p_event_id;
  if not found then return; end if;

  for w in select * from public.workflows
    where business_id=ev.business_id and is_active=true
      and trigger_type in ('on_create','on_update')
      and (trigger_config->>'event_type'=ev.event_type or exists(
        select 1 from jsonb_array_elements_text(coalesce(trigger_config->'event_types','[]'::jsonb)) et
        where et=ev.event_type))
  loop
    select coalesce(nullif(ev.actor_id::text,'')::uuid,w.owner_id,w.created_by,
      (select s.id from public.staff s where s.business_id=ev.business_id and s.is_active=true
       order by case when s.role in ('owner','admin') then 0 else 1 end,s.id limit 1))
      into actor_id;

    event_key:='business-event:'||ev.id::text||':workflow:'||w.id::text;
    run_id:=public.execute_business_workflow_core(w.id,actor_id,jsonb_build_object(
      'idempotency_key',event_key,'event_id',ev.id,'event_type',ev.event_type,
      'entity_type',ev.entity_type,'entity_id',ev.entity_id,
      'payload',coalesce(ev.payload,'{}'::jsonb),
      'related_entities',coalesce(ev.related_entities,'[]'::jsonb),
      'source',ev.source,'retry_count',0,'max_retries',3));
    update public.workflow_runs set output_data=output_data||
      jsonb_build_object('event_id',ev.id,'event_type',ev.event_type) where id=run_id;
  end loop;
end;
$$;

revoke all on function public.run_workflows_for_business_event(uuid) from public,anon,authenticated;

create or replace function public.process_business_event(p_event_id uuid)
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare ev record; h record; v_err text;
begin
  select * into ev from public.business_events where id=p_event_id;
  if not found then return; end if;
  update public.business_events set processed=false,processing_error=null where id=p_event_id;

  for h in select handler_fn from public.business_event_handlers
    where event_type=ev.event_type and is_active order by run_order
  loop
    begin execute format('select %I(%L)',h.handler_fn,p_event_id);
    exception when others then
      v_err:=sqlerrm;
      update public.business_events set processing_error=coalesce(processing_error,'')||
        h.handler_fn||': '||v_err||E'\n' where id=p_event_id;
    end;
  end loop;

  begin perform public.run_workflows_for_business_event(p_event_id);
  exception when others then
    v_err:=sqlerrm;
    update public.business_events set processing_error=coalesce(processing_error,'')||
      'workflow_bridge: '||v_err||E'\n' where id=p_event_id;
  end;

  update public.business_events set processed=true,processed_at=now() where id=p_event_id;
end;
$$;

create or replace function public.run_scheduled_workflows()
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare w record; actor_id uuid; run_id uuid;
begin
  for w in select * from public.workflows
    where is_active=true and trigger_type='scheduled'
      and coalesce(schedule_interval_minutes,0)>0
      and (next_run_at is null or next_run_at<=now())
    order by next_run_at nulls first,created_at for update skip locked
  loop
    select coalesce(w.owner_id,w.created_by,
      (select s.id from public.staff s where s.business_id=w.business_id and s.is_active=true
       order by case when s.role in ('owner','admin') then 0 else 1 end,s.id limit 1))
      into actor_id;

    run_id:=public.execute_business_workflow_core(w.id,actor_id,jsonb_build_object(
      'idempotency_key','scheduled:'||w.id::text||':'||to_char(now(),'YYYYMMDDHH24MI'),
      'scheduled_at',now(),'retry_count',0,'max_retries',3));

    update public.workflows set last_scheduled_at=now(),
      next_run_at=now()+make_interval(mins=>greatest(schedule_interval_minutes,1))
      where id=w.id;
  end loop;
end;
$$;

revoke all on function public.run_scheduled_workflows() from public,anon,authenticated;

create or replace function public.retry_failed_workflows()
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare r record; w record; actor_id uuid; new_run uuid; next_retry integer;
begin
  for r in select * from public.workflow_runs
    where status='failed' and dead_lettered=false and next_retry_at is not null
      and next_retry_at<=now() order by next_retry_at limit 100 for update skip locked
  loop
    select * into w from public.workflows where id=r.workflow_id;
    if not found then continue; end if;

    if r.retry_count>=r.max_retries then
      update public.workflow_runs set dead_lettered=true,next_retry_at=null where id=r.id;
      continue;
    end if;

    next_retry:=r.retry_count+1;
    actor_id:=coalesce(nullif(r.input_data->>'actor_staff_id','')::uuid,w.owner_id,w.created_by,
      (select s.id from public.staff s where s.business_id=w.business_id and s.is_active=true
       order by case when s.role in ('owner','admin') then 0 else 1 end,s.id limit 1));

    new_run:=public.execute_business_workflow_core(w.id,actor_id,
      r.input_data||jsonb_build_object('retry_count',next_retry,'max_retries',r.max_retries,
        'idempotency_key',coalesce(r.input_data->>'idempotency_key',r.id::text)||':retry:'||next_retry));

    update public.workflow_runs set next_retry_at=null where id=r.id;

    if (select status from public.workflow_runs where id=new_run)='failed'
       and (select dead_lettered from public.workflow_runs where id=new_run) then
      insert into public.notifications(business_id,staff_id,user_id,type,title,message,source_type,source_id,read,is_read)
      select w.business_id,s.id,s.user_id,'process','Process needs attention',
        w.name||' failed after its automatic retries and needs review.',
        'workflow',w.id,false,false
      from public.staff s where s.id=actor_id and s.is_active=true;
    end if;
  end loop;
end;
$$;

revoke all on function public.retry_failed_workflows() from public,anon,authenticated;

-- pg_cron is present on Supabase but absent on a bare Postgres (CI), where
-- `cron.job` does not exist. Guarded so the migration no-ops instead of aborting;
-- same pattern as 092_intelligence_cron_schedules.sql.
do $$
begin
  if not exists(select 1 from cron.job where jobname='avenize-reusable-processes') then
    perform cron.schedule('avenize-reusable-processes','* * * * *',
      'select public.run_scheduled_workflows(); select public.retry_failed_workflows();');
  end if;
exception when others then null;
end $$;

comment on column public.workflows.schedule_interval_minutes is 'Automatic schedule interval in minutes for scheduled reusable processes.';
comment on column public.workflows.next_run_at is 'Next server-side execution time for a scheduled reusable process.';
comment on function public.run_workflows_for_business_event(uuid) is 'Internal bridge from the canonical business event bus to active reusable processes.';
