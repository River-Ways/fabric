-- Scheduled business workflow execution.
-- Runs active scheduled workflows from the database worker without exposing a
-- privileged execution path to application users.
create or replace function public.execute_business_workflow(
  p_workflow_id uuid,
  p_actor_staff_id uuid default null,
  p_input jsonb default '{}'::jsonb,
  p_system_run boolean default false
) returns uuid
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  w record;
  actor record;
  run_id uuid;
  step jsonb;
  cfg jsonb;
  step_results jsonb := '[]'::jsonb;
  step_status text;
  waiting boolean := false;
  idx integer := 0;
  target_staff uuid;
  doc_id uuid;
  channel_id uuid;
  idempotency text;
  existing_run uuid;
begin
  if p_system_run and session_user <> 'postgres' then
    raise exception 'System workflow execution is internal only';
  end if;

  select * into w from public.workflows where id = p_workflow_id;
  if not found then raise exception 'Workflow not found'; end if;

  if p_system_run then
    if not w.is_active or w.trigger_type <> 'scheduled' then
      raise exception 'Workflow is not an active scheduled workflow';
    end if;
    if w.next_run_at is not null and w.next_run_at > now() then
      raise exception 'Workflow is not due yet';
    end if;
    select s.id, s.user_id, s.business_id, s.is_active
      into actor
    from public.staff s
    where s.id = coalesce(p_actor_staff_id, w.owner_id, w.created_by)
      and s.business_id = w.business_id
      and s.is_active = true
    limit 1;
  else
    select s.id, s.user_id, s.business_id, s.is_active
      into actor
    from public.staff s
    where s.business_id = w.business_id
      and s.is_active = true
      and (p_actor_staff_id is null or s.id = p_actor_staff_id)
      and s.user_id = auth.uid()
    limit 1;
  end if;

  if not found then raise exception 'No active workflow actor is available'; end if;

  idempotency := nullif(p_input->>'idempotency_key','');
  if idempotency is not null then
    select id into existing_run
    from public.workflow_runs
    where workflow_id = w.id
      and input_data->>'idempotency_key' = idempotency
    order by started_at desc limit 1;
    if existing_run is not null then return existing_run; end if;
  end if;

  insert into public.workflow_runs(workflow_id,status,input_data,output_data,started_at)
  values (
    w.id,'running',
    coalesce(p_input,'{}'::jsonb) ||
      jsonb_build_object('actor_staff_id',actor.id,'idempotency_key',idempotency,'system_run',p_system_run),
    '{}'::jsonb,now()
  ) returning id into run_id;

  for step in select value from jsonb_array_elements(coalesce(w.steps,'[]'::jsonb))
  loop
    idx := idx + 1;
    cfg := coalesce(step->'config','{}'::jsonb);

    if coalesce(step->>'type','action') = 'delay' then
      waiting := true;
      step_results := step_results ||
        jsonb_build_array(jsonb_build_object('step',coalesce(step->>'id',idx::text),'status','waiting'));
      exit;
    end if;

    if coalesce(step->>'type','action') <> 'action' then
      step_results := step_results ||
        jsonb_build_array(jsonb_build_object('step',coalesce(step->>'id',idx::text),'status','skipped'));
      continue;
    end if;

    case cfg->>'action_type'
      when 'create_task' then
        target_staff := nullif(cfg->>'assignee_id','')::uuid;
        if target_staff is not null and not exists (
          select 1 from public.staff s
          where s.id=target_staff and s.business_id=w.business_id and s.is_active=true
        ) then
          raise exception 'Selected task assignee does not belong to this business';
        end if;
        insert into public.tasks(
          business_id,title,description,status,priority,assignee_id,due_date,created_by
        )
        values (
          w.business_id,
          coalesce(cfg->>'title',w.name || ' — process task'),
          nullif(cfg->>'description',''),
          'todo',
          coalesce(cfg->>'priority','medium'),
          target_staff,
          now() + make_interval(
            hours => greatest(coalesce(nullif(cfg->>'due_hours','')::integer,24),1)
          ),
          actor.id
        );
        step_status := 'completed';

      when 'send_notification' then
        target_staff := coalesce(nullif(cfg->>'staff_id','')::uuid, actor.id);
        insert into public.notifications(
          business_id,staff_id,user_id,type,title,message,source_type,source_id,read,is_read
        )
        select
          w.business_id,target_staff,s.user_id,'process',
          coalesce(cfg->>'title',w.name),
          coalesce(cfg->>'message','A business process needs your attention.'),
          'workflow',w.id,false,false
        from public.staff s
        where s.id=target_staff
          and s.business_id=w.business_id
          and s.is_active=true;
        if not found then
          raise exception 'Notification recipient is not an active member of this business';
        end if;
        step_status := 'completed';

      when 'send_message' then
        channel_id := nullif(cfg->>'channel_id','')::uuid;
        if channel_id is null then
          raise exception 'Message step requires a conversation';
        end if;
        if not exists (
          select 1 from public.channel_members cm
          where cm.channel_id=channel_id and cm.staff_id=actor.id
        ) then
          raise exception 'Workflow owner is not a member of the selected conversation';
        end if;
        insert into public.messages(channel_id,sender_id,content,message_type)
        values(channel_id,actor.id,coalesce(cfg->>'message',w.name),'text');
        step_status := 'completed';

      when 'share_document' then
        channel_id := nullif(cfg->>'channel_id','')::uuid;
        doc_id := nullif(cfg->>'document_id','')::uuid;
        if channel_id is null or doc_id is null then
          raise exception 'Document sharing requires a document and conversation';
        end if;
        if not exists (
          select 1 from public.documents d
          where d.id=doc_id and d.business_id=w.business_id
        ) then
          raise exception 'Selected document does not belong to this business';
        end if;
        if not exists (
          select 1 from public.channel_members cm
          where cm.channel_id=channel_id and cm.staff_id=actor.id
        ) then
          raise exception 'Workflow owner is not a member of the selected conversation';
        end if;
        insert into public.messages(
          channel_id,sender_id,content,message_type,
          shared_document_id,shared_document_access,shared_document_expires_at
        )
        values(
          channel_id,actor.id,
          coalesce(cfg->>'message','Shared a business document with you.'),
          'file',doc_id,coalesce(cfg->>'access','view'),
          case when nullif(cfg->>'expires_hours','') is null then null
               else now() + make_interval(
                 hours => greatest((cfg->>'expires_hours')::integer,1)
               ) end
        );
        step_status := 'completed';

      else
        raise exception 'Unsupported workflow action: %',
          coalesce(cfg->>'action_type','(none)');
    end case;

    step_results := step_results ||
      jsonb_build_array(
        jsonb_build_object(
          'step',coalesce(step->>'id',idx::text),
          'status',step_status
        )
      );
  end loop;

  update public.workflow_runs
  set status=case when waiting then 'waiting' else 'completed' end,
      output_data=jsonb_build_object('steps',step_results),
      completed_at=case when waiting then null else now() end
  where id=run_id;

  update public.workflows
  set
    run_count=coalesce(run_count,0)+1,
    last_run_at=now(),
    last_error=null,
    next_run_at=case
      when p_system_run and schedule_interval_minutes is not null
      then now() + make_interval(mins => greatest(schedule_interval_minutes,15))
      else next_run_at
    end,
    last_scheduled_at=case when p_system_run then now() else last_scheduled_at end,
    updated_at=now()
  where id=w.id;

  return run_id;

exception when others then
  if run_id is not null then
    update public.workflow_runs
    set status='failed',
        error_message=sqlerrm,
        output_data=jsonb_build_object('steps',step_results),
        completed_at=now()
    where id=run_id;
    update public.workflows
    set last_error=sqlerrm,updated_at=now()
    where id=w.id;
  end if;
  raise;
end;
$$;

revoke all on function public.execute_business_workflow(uuid,uuid,jsonb,boolean) from public;
grant execute on function public.execute_business_workflow(uuid,uuid,jsonb,boolean) to authenticated;

create or replace function public.process_due_business_workflows()
returns integer
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  w record;
  processed integer := 0;
begin
  if session_user <> 'postgres' then
    raise exception 'Workflow scheduler is internal only';
  end if;

  for w in
    select id, owner_id, created_by
    from public.workflows
    where is_active=true
      and trigger_type='scheduled'
      and (next_run_at is null or next_run_at <= now())
    order by next_run_at nulls first, created_at
    for update skip locked
  loop
    begin
      perform public.execute_business_workflow(
        w.id,
        coalesce(w.owner_id,w.created_by),
        jsonb_build_object(
          'idempotency_key',
          'schedule-' || w.id::text || '-' ||
          to_char(clock_timestamp(),'YYYYMMDDHH24MISS')
        ),
        true
      );
      processed := processed + 1;
    exception when others then
      update public.workflows
      set last_error=sqlerrm,updated_at=now()
      where id=w.id;
    end;
  end loop;

  return processed;
end;
$$;

revoke all on function public.process_due_business_workflows() from public;
revoke execute on function public.process_due_business_workflows() from authenticated, anon;
grant execute on function public.process_due_business_workflows() to postgres;

-- pg_cron exists on Supabase, not on a bare Postgres (CI); guarded so a DB
-- without it no-ops rather than aborting the migration.
do $$
begin
  if not exists (
    select 1 from cron.job
    where jobname='avenize-process-due-workflows'
  ) then
    perform cron.schedule(
      'avenize-process-due-workflows',
      '*/5 * * * *',
      'select public.process_due_business_workflows();'
    );
  end if;
exception when others then null;
end $$;
