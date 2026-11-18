-- Explicit business scope for attendance mutations. Multi-business users must
-- select the business; legacy single-business callers retain the safe default.
DROP FUNCTION IF EXISTS public.clock_in_staff(numeric,numeric,numeric,text,text,uuid);
DROP FUNCTION IF EXISTS public.clock_out_staff(numeric,numeric,numeric,text,text,uuid);
DROP FUNCTION IF EXISTS public.resolve_stale_attendance_session(uuid);
DROP FUNCTION IF EXISTS public.supersede_abandoned_attendance_sessions(uuid,uuid);

-- Attendance single-open-session invariant.
--
-- Defect (reproduced on postgres:15 against the real RPCs, not inferred):
-- clock_in_staff resolved "is a session already open?" by looking only for a row
-- dated to TODAY. An abandoned session is dated to an earlier day, so the lookup
-- missed it and the insert created a SECOND open session for the same employee.
--
--   seed one open session 25h old
--   clock_out_staff()  -> ERROR: STALE_SESSION   (guard working as designed)
--   clock_in_staff()   -> {"ok": true, duplicate: false}   <-- second row created
--   select count(*) from attendance_records where check_out_at is null  ->  2
--
-- The consequence is a stranded timer that no normal action clears. clock_out_staff
-- closes only the newest open row (`order by date desc limit 1`), so after a full
-- check-in/check-out cycle the older row is still open; the client reads the most
-- recent open session and therefore reports a stale session on every later visit,
-- while resolve_stale_attendance_session can only repair one row at a time.
--
-- Fix: enforce the invariant the rest of the system already assumes — at most ONE
-- open session per employee.
--   * clock_in_staff: a live open session still returns duplicate:true (a double-tap
--     stays idempotent, and no second row is ever created). An open session that has
--     already exceeded attendance_max_session_hours is abandoned by definition, so it
--     is superseded at the configured maximum rather than blocking a new day's work.
--   * clock_out_staff: closing out also supersedes any OTHER abandoned open session,
--     so one action cannot leave a stranded timer behind.
--   * resolve_stale_attendance_session: repairs every abandoned open session, so the
--     explicit recovery action actually finishes the job.
--
-- Nothing here invents time: a superseded session is recorded at the configured
-- maximum, and its duration is deterministic from the original check-in.
--
-- Security unchanged: SECURITY DEFINER, search_path pinned, staff resolved from
-- auth.uid() server-side, grants re-asserted, anon/public revoked.

create or replace function public.clock_in_staff(
  p_lat numeric default null,
  p_lng numeric default null,
  p_accuracy_meters numeric default null,
  p_device text default null,
  p_network_state text default 'online',
  p_client_event_id uuid default gen_random_uuid(),
  p_business_id uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_staff public.staff%rowtype;
  v_membership_count integer;
  v_policy public.attendance_policies%rowtype;
  v_location public.business_locations%rowtype;
  v_record public.attendance_records%rowtype;
  v_open public.attendance_records%rowtype;
  v_local_date date;
  v_now timestamptz := now();
  v_distance numeric;
  v_status text := 'present';
  v_verification text := 'unverified';
  v_reason text := 'No business location configured';
  v_event_id uuid;
  v_max_hours integer := public.attendance_max_session_hours();
begin
  if p_business_id is null then
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='22023',message='BUSINESS_ID_REQUIRED';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  else
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='42501',message='AMBIGUOUS_STAFF_MEMBERSHIP';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  end if;
  if v_staff.id is null then
    raise exception using errcode='42501',message='STAFF_NOT_FOUND';
  end if;

  select * into v_policy from public.attendance_policies where business_id=v_staff.business_id;
  v_local_date := (v_now at time zone coalesce(v_policy.timezone,'Africa/Lagos'))::date;

  -- The session that can block a check-in is the OPEN one, whichever day it is
  -- dated to. Keying this on today's date is what created the duplicate.
  select * into v_open
    from public.attendance_records
   where staff_id=v_staff.id
     and check_in_at is not null
     and check_out_at is null
   order by date desc
   limit 1
   for update;

  if v_open.id is not null then
    if v_open.check_in_at >= v_now - make_interval(hours => v_max_hours) then
      return jsonb_build_object(
        'ok',true,'duplicate',true,'attendance_id',v_open.id,
        'status',v_open.status,'verification_status',v_open.verification_status
      );
    end if;
    update public.attendance_records
       set check_out_at=v_open.check_in_at + make_interval(hours => v_max_hours),
           check_out=(v_open.check_in_at + make_interval(hours => v_max_hours))::time,
           work_hours=round(v_max_hours::numeric,2),
           verification_reason='Superseded abandoned session at the configured maximum duration',
           server_received_at=v_now,
           evidence=coalesce(evidence,'{}'::jsonb) || jsonb_build_object(
             'source','superseded_stale_session','superseded_at',v_now,'max_session_hours',v_max_hours
           )
     where id=v_open.id;
  end if;

  -- Historical data may already contain more than one abandoned open row.
  -- Close every remaining stale row before creating today's session; otherwise
  -- the one-open-session invariant is still violated after a successful check-in.
  perform public.supersede_abandoned_attendance_sessions(v_staff.id, v_staff.business_id, null);

  select * into v_record from public.attendance_records where staff_id=v_staff.id and date=v_local_date for update;

  if v_record.id is not null and v_record.check_in_at is not null then
    return jsonb_build_object(
      'ok',true,'duplicate',true,'attendance_id',v_record.id,
      'status',v_record.status,'verification_status',v_record.verification_status
    );
  end if;

  select * into v_location from public.business_locations where business_id=v_staff.business_id and is_active=true and is_primary=true limit 1;

  if p_lat is not null and p_lng is not null and v_location.id is not null then
    v_distance:=extensions.st_distance(v_location.location,extensions.st_setsrid(extensions.st_makepoint(p_lng::double precision,p_lat::double precision),4326)::extensions.geography);
    if v_distance<=coalesce(v_location.radius_meters,v_policy.default_radius_meters,150) then
      v_verification:='verified';v_reason:='Within expected business location';
    else
      v_verification:='outside_geofence';v_reason:='Outside expected business location radius';
      if coalesce(v_policy.block_outside_geofence,false) then
        raise exception using errcode='P0001',message='OUTSIDE_GEOFENCE';
      end if;
    end if;
  elsif coalesce(v_policy.require_location,false) then
    raise exception using errcode='P0001',message='LOCATION_REQUIRED';
  end if;

  if (v_now at time zone coalesce(v_policy.timezone,'Africa/Lagos'))::time>(coalesce(v_policy.work_start,'09:00'::time)+make_interval(mins=>coalesce(v_policy.grace_minutes,15))) then
    v_status:='late';
  end if;

  if v_record.id is null then
    insert into public.attendance_records(staff_id,business_id,date,check_in_at,check_in,status,check_in_lat,check_in_lng,check_in_accuracy_meters,check_in_distance_meters,verification_status,verification_reason,evidence,client_event_id,server_received_at)
    values(v_staff.id,v_staff.business_id,v_local_date,v_now,v_now::time,v_status,p_lat,p_lng,p_accuracy_meters,v_distance,v_verification,v_reason,jsonb_build_object('captured_at',v_now,'source','staff_clock_in'),p_client_event_id,v_now)
    returning * into v_record;
  else
    update public.attendance_records set check_in_at=v_now,check_in=v_now::time,status=v_status,check_in_lat=p_lat,check_in_lng=p_lng,check_in_accuracy_meters=p_accuracy_meters,check_in_distance_meters=v_distance,verification_status=v_verification,verification_reason=v_reason,client_event_id=p_client_event_id,server_received_at=v_now,evidence=jsonb_build_object('captured_at',v_now,'source','staff_clock_in') where id=v_record.id returning * into v_record;
  end if;

  insert into public.attendance_events(business_id,staff_id,attendance_record_id,event_type,client_event_id,captured_at,server_received_at,latitude,longitude,accuracy_meters,distance_meters,verification_status,verification_reason,device,network_state,evidence)
  values(v_staff.business_id,v_staff.id,v_record.id,'clock_in',p_client_event_id,v_now,v_now,p_lat,p_lng,p_accuracy_meters,v_distance,v_verification,v_reason,p_device,p_network_state,jsonb_build_object('attendance_status',v_status))
  on conflict(client_event_id) do nothing returning id into v_event_id;

  return jsonb_build_object('ok',true,'duplicate',false,'attendance_id',v_record.id,'event_id',coalesce(v_event_id,p_client_event_id),'status',v_status,'verification_status',v_verification,'verification_reason',v_reason,'distance_meters',v_distance);
end; $$;

revoke all on function public.clock_in_staff(numeric,numeric,numeric,text,text,uuid,uuid) from public,anon;
grant execute on function public.clock_in_staff(numeric,numeric,numeric,text,text,uuid,uuid) to authenticated;

-- Closing out also clears any OTHER abandoned open session, so one action cannot
-- leave a stranded timer behind (the historical duplicate-open-row defect).
--
-- SECURITY: this is SECURITY DEFINER and takes a staff id, so the id MUST be
-- derived from the caller's own session rather than trusted as an argument.
-- An unauthenticated argument here let any authenticated user close another
-- tenant's open sessions (verified: an outsider in business B closed business
-- A's session). The caller's own staff row is the only one this may touch.
create or replace function public.supersede_abandoned_attendance_sessions(
  p_staff_id uuid,
  p_business_id uuid,
  p_except_record_id uuid default null
) returns integer language plpgsql security definer set search_path='' as $$
declare
  v_now timestamptz := now();
  v_max_hours integer := public.attendance_max_session_hours();
  v_count integer := 0;
  v_self uuid;
begin
  -- Resolve the caller's own staff row. Internal callers (clock_in/clock_out)
  -- pass the id they already resolved from auth.uid(); an external caller must
  -- match it, so a forged id simply finds no matching row and does nothing.
  select s.id into v_self from public.staff s
   where s.id = p_staff_id
     and s.user_id = (select auth.uid())
     and s.business_id = p_business_id
     and coalesce(s.is_active,true)
     and coalesce(s.active,true)
   limit 1;
  if v_self is null or v_self <> p_staff_id then
    return 0;
  end if;

  update public.attendance_records
     set check_out_at=check_in_at + make_interval(hours => v_max_hours),
         check_out=(check_in_at + make_interval(hours => v_max_hours))::time,
         work_hours=round(v_max_hours::numeric,2),
         verification_reason='Superseded abandoned session at the configured maximum duration',
         server_received_at=v_now,
         evidence=coalesce(evidence,'{}'::jsonb) || jsonb_build_object(
           'source','superseded_stale_session','superseded_at',v_now,'max_session_hours',v_max_hours
         )
   where staff_id=p_staff_id
     and business_id=p_business_id
     and check_in_at is not null
     and check_out_at is null
     and check_in_at < v_now - make_interval(hours => v_max_hours)
     and (p_except_record_id is null or id <> p_except_record_id);
  get diagnostics v_count = row_count;
  return v_count;
end; $$;

revoke all on function public.supersede_abandoned_attendance_sessions(uuid,uuid,uuid) from public,anon,authenticated;

create or replace function public.clock_out_staff(
  p_lat numeric default null,
  p_lng numeric default null,
  p_accuracy_meters numeric default null,
  p_device text default null,
  p_network_state text default 'online',
  p_client_event_id uuid default gen_random_uuid(),
  p_business_id uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_staff public.staff%rowtype;
  v_membership_count integer;
  v_policy public.attendance_policies%rowtype;
  v_location public.business_locations%rowtype;
  v_record public.attendance_records%rowtype;
  v_now timestamptz := now();
  v_distance numeric;
  v_verification text := 'unverified';
  v_reason text := 'No business location configured';
  v_event_id uuid;
  v_hours numeric;
  v_max_hours integer := public.attendance_max_session_hours();
begin
  if p_business_id is null then
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='22023',message='BUSINESS_ID_REQUIRED';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  else
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='42501',message='AMBIGUOUS_STAFF_MEMBERSHIP';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  end if;
  if v_staff.id is null then
    raise exception using errcode='42501',message='STAFF_NOT_FOUND';
  end if;

  select * into v_policy from public.attendance_policies where business_id=v_staff.business_id;

  select * into v_record
    from public.attendance_records
   where staff_id=v_staff.id
     and check_in_at is not null
     and check_out_at is null
   order by date desc
   limit 1
   for update;

  if v_record.id is null then
    select * into v_record
      from public.attendance_records
     where staff_id=v_staff.id
       and check_out_at is not null
       and check_out_at > v_now - make_interval(hours => v_max_hours)
     order by check_out_at desc
     limit 1;
    if v_record.id is not null then
      return jsonb_build_object(
        'ok',true,'duplicate',true,'attendance_id',v_record.id,
        'status',v_record.status,'work_hours',v_record.work_hours
      );
    end if;
    raise exception using errcode='P0001',message='NOT_CLOCKED_IN';
  end if;

  -- Abandoned-session guard: refuse to invent a duration for a session nobody
  -- closed. Distinct code so the client can explain it rather than show a
  -- generic failure.
  if v_record.check_in_at < v_now - make_interval(hours => v_max_hours) then
    raise exception using errcode='P0001',message='STALE_SESSION';
  end if;

  select * into v_location
    from public.business_locations
   where business_id=v_staff.business_id and is_active=true and is_primary=true
   limit 1;

  if p_lat is not null and p_lng is not null and v_location.id is not null then
    v_distance := extensions.st_distance(
      v_location.location,
      extensions.st_setsrid(extensions.st_makepoint(p_lng::double precision,p_lat::double precision),4326)::extensions.geography
    );
    if v_distance <= coalesce(v_location.radius_meters,v_policy.default_radius_meters,150) then
      v_verification := 'verified';
      v_reason := 'Within expected business location';
    else
      v_verification := 'outside_geofence';
      v_reason := 'Outside expected business location radius';
    end if;
  elsif coalesce(v_policy.require_location,false) then
    raise exception using errcode='P0001',message='LOCATION_REQUIRED';
  end if;

  v_hours := greatest(0, extract(epoch from (v_now - v_record.check_in_at))/3600.0);

  update public.attendance_records set
    check_out_at=v_now,
    check_out=v_now::time,
    work_hours=round(v_hours::numeric,2),
    check_out_lat=p_lat,
    check_out_lng=p_lng,
    check_out_accuracy_meters=p_accuracy_meters,
    check_out_distance_meters=v_distance,
    verification_status=case
      when verification_status='verified' and v_verification='verified' then 'verified'
      else coalesce(v_verification,verification_status)
    end,
    verification_reason=v_reason,
    server_received_at=v_now
  where id=v_record.id
  returning * into v_record;

  insert into public.attendance_events(
    business_id,staff_id,attendance_record_id,event_type,client_event_id,
    captured_at,server_received_at,latitude,longitude,accuracy_meters,
    distance_meters,verification_status,verification_reason,device,
    network_state,evidence
  ) values (
    v_staff.business_id,v_staff.id,v_record.id,'clock_out',p_client_event_id,
    v_now,v_now,p_lat,p_lng,p_accuracy_meters,
    v_distance,v_verification,v_reason,p_device,
    p_network_state,jsonb_build_object('work_hours',v_record.work_hours)
  )
  on conflict(client_event_id) do nothing
  returning id into v_event_id;

  perform public.supersede_abandoned_attendance_sessions(v_staff.id, v_staff.business_id, v_record.id);

  return jsonb_build_object(
    'ok',true,'duplicate',false,'attendance_id',v_record.id,
    'event_id',coalesce(v_event_id,p_client_event_id),
    'work_hours',v_record.work_hours,
    'verification_status',v_record.verification_status,
    'verification_reason',v_record.verification_reason
  );
end; $$;

revoke all on function public.clock_out_staff(numeric,numeric,numeric,text,text,uuid,uuid) from public,anon;
grant execute on function public.clock_out_staff(numeric,numeric,numeric,text,text,uuid,uuid) to authenticated;

-- Explicit recovery must finish the job: repair EVERY abandoned open session, not
-- just the most recent one, so a user with historical duplicates is fully restored.
create or replace function public.resolve_stale_attendance_session(
  p_client_event_id uuid default gen_random_uuid(),
  p_business_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path=''
as $$
declare
  v_staff public.staff%rowtype;
  v_membership_count integer;
  v_record public.attendance_records%rowtype;
  v_now timestamptz := now();
  v_close_at timestamptz;
  v_hours numeric;
  v_event_id uuid;
  v_repaired integer := 0;
  v_max_hours integer := public.attendance_max_session_hours();
begin
  if p_business_id is null then
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='22023',message='BUSINESS_ID_REQUIRED';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  else
    select count(*) into v_membership_count
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true);
    if v_membership_count = 0 then
      raise exception using errcode='42501',message='STAFF_NOT_FOUND';
    end if;
    if v_membership_count <> 1 then
      raise exception using errcode='42501',message='AMBIGUOUS_STAFF_MEMBERSHIP';
    end if;
    select * into v_staff
      from public.staff s
     where s.user_id=(select auth.uid())
       and s.business_id=p_business_id
       and coalesce(s.is_active,true)
       and coalesce(s.active,true)
     limit 1
     for update;
  end if;

  if v_staff.id is null then
    raise exception using errcode='42501', message='STAFF_NOT_FOUND';
  end if;

  for v_record in
    select * from public.attendance_records
     where staff_id=v_staff.id
       and check_in_at is not null
       and check_out_at is null
     order by date desc
     for update
  loop
    if v_record.check_in_at < v_now - make_interval(hours => v_max_hours) then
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
        v_staff.business_id,v_staff.id,v_record.id,'clock_out',
        case when v_repaired = 0 then p_client_event_id else gen_random_uuid() end,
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

      v_repaired := v_repaired + 1;
    end if;
  end loop;

  if v_repaired = 0 then
    -- Distinguish "nothing open" from "open but not stale" so the client can
    -- explain the real state instead of a generic failure.
    if exists (select 1 from public.attendance_records where staff_id=v_staff.id and check_in_at is not null and check_out_at is null) then
      raise exception using errcode='P0001', message='SESSION_NOT_STALE';
    end if;
    raise exception using errcode='P0001', message='NOT_CLOCKED_IN';
  end if;

  select * into v_record
    from public.attendance_records
   where staff_id=v_staff.id
   order by check_out_at desc nulls last
   limit 1;

  return jsonb_build_object(
    'ok',true,
    'recovered',true,
    'repaired',v_repaired,
    'attendance_id',v_record.id,
    'event_id',coalesce(v_event_id,p_client_event_id),
    'work_hours',v_record.work_hours,
    'check_out_at',v_record.check_out_at
  );
end;
$$;

revoke all on function public.resolve_stale_attendance_session(uuid,uuid) from public,anon;
grant execute on function public.resolve_stale_attendance_session(uuid,uuid) to authenticated;

notify pgrst,'reload schema';
