-- Stale attendance session recovery.
--
-- The normal clock_out_staff path intentionally refuses sessions older than the
-- 24-hour maximum so it never invents a duration. That guard must not strand
-- the employee forever, however: a stale timer needs an explicit recovery path.
-- This RPC closes only an actually-open session older than the same maximum,
-- caps recorded time at 24 hours, and records the recovery in the attendance
-- event evidence. It is intentionally explicit and idempotent.

create or replace function public.resolve_stale_attendance_session(
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb
language plpgsql
security definer
set search_path=''
as $$
declare
  v_staff public.staff%rowtype;
  v_record public.attendance_records%rowtype;
  v_now timestamptz := now();
  v_close_at timestamptz;
  v_hours numeric;
  v_event_id uuid;
  v_max_hours integer := public.attendance_max_session_hours();
begin
  select * into v_staff
    from public.staff
   where user_id=(select auth.uid())
   limit 1;

  if v_staff.id is null then
    raise exception using errcode='42501', message='STAFF_NOT_FOUND';
  end if;

  select * into v_record
    from public.attendance_records
   where staff_id=v_staff.id
     and check_in_at is not null
     and check_out_at is null
   order by date desc
   limit 1
   for update;

  if v_record.id is null then
    raise exception using errcode='P0001', message='NOT_CLOCKED_IN';
  end if;

  if v_record.check_in_at >= v_now - make_interval(hours => v_max_hours) then
    raise exception using errcode='P0001', message='SESSION_NOT_STALE';
  end if;

  -- Never claim work beyond the configured maximum. The recovery timestamp is
  -- deterministic from the original check-in, so the timer cannot keep running.
  v_close_at := v_record.check_in_at + make_interval(hours => v_max_hours);
  v_hours := v_max_hours;

  update public.attendance_records
     set check_out_at=v_close_at,
         check_out=v_close_at::time,
         work_hours=round(v_hours::numeric,2),
         verification_reason='Stale session recovered at the configured maximum duration',
         server_received_at=v_now,
         evidence=coalesce(evidence,'{}'::jsonb) || jsonb_build_object(
           'source','stale_session_recovery',
           'recovered_at',v_now,
           'max_session_hours',v_max_hours
         )
   where id=v_record.id
   returning * into v_record;

  insert into public.attendance_events(
    business_id,staff_id,attendance_record_id,event_type,client_event_id,
    captured_at,server_received_at,verification_status,verification_reason,
    network_state,evidence
  ) values (
    v_staff.business_id,v_staff.id,v_record.id,'clock_out',p_client_event_id,
    v_now,v_now,v_record.verification_status,
    'Stale session recovered at the configured maximum duration',
    'online',
    jsonb_build_object(
      'source','stale_session_recovery',
      'check_in_at',v_record.check_in_at,
      'check_out_at',v_record.check_out_at,
      'work_hours',v_record.work_hours,
      'max_session_hours',v_max_hours
    )
  )
  on conflict(client_event_id) do nothing
  returning id into v_event_id;

  return jsonb_build_object(
    'ok',true,
    'recovered',true,
    'attendance_id',v_record.id,
    'event_id',coalesce(v_event_id,p_client_event_id),
    'work_hours',v_record.work_hours,
    'check_out_at',v_record.check_out_at
  );
end;
$$;

revoke all on function public.resolve_stale_attendance_session(uuid) from public,anon;
grant execute on function public.resolve_stale_attendance_session(uuid) to authenticated;

notify pgrst,'reload schema';
