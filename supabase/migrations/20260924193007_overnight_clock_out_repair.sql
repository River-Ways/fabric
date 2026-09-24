-- Overnight clock-out repair.
--
-- Defect (reproduced on postgres:15, not inferred): clock_out_staff resolved the
-- attendance row by TODAY'S local date only —
--
--   v_local_date := (v_now at time zone coalesce(v_policy.timezone,'Africa/Lagos'))::date;
--   select * into v_record from attendance_records
--     where staff_id = v_staff.id and date = v_local_date;
--   if v_record.id is null or v_record.check_in_at is null then
--     raise exception 'NOT_CLOCKED_IN';
--   end if;
--
-- A shift that crosses midnight writes its row under the check-in date, so after
-- midnight the lookup finds no row and raises NOT_CLOCKED_IN. A night-shift
-- worker can clock in but never clock out; the session stays open forever and
-- no work_hours are ever recorded. Reproduced for Africa/Lagos and for a
-- non-Lagos policy (America/New_York).
--
-- Fix: resolve the session that is actually OPEN, bounded so an abandoned
-- session cannot be silently closed months later with a fabricated duration.
--
-- Behaviour preserved deliberately:
--   * NOT_CLOCKED_IN is still raised when there is genuinely nothing to close,
--     so the client's existing error handling is unchanged.
--   * A repeat clock-out on a session closed within the last v_max_hours still
--     returns duplicate:true (idempotent), so double-taps stay safe. This
--     deliberately does NOT key on today's date: an overnight shift closes a
--     row dated to the check-in day, so a date-keyed lookup raised
--     NOT_CLOCKED_IN for exactly the shift this migration fixes.
--   * Lagos same-day behaviour is bit-identical.
--
-- Security unchanged: SECURITY DEFINER, search_path pinned, staff resolved from
-- auth.uid() server-side, grants re-asserted, anon/public revoked.

-- A session older than this is treated as abandoned rather than closed with an
-- invented duration. Generous enough for any real shift, including overnight.
create or replace function public.attendance_max_session_hours()
returns integer language sql immutable as $$ select 24 $$;

create or replace function public.clock_out_staff(
  p_lat numeric default null,
  p_lng numeric default null,
  p_accuracy_meters numeric default null,
  p_device text default null,
  p_network_state text default 'online',
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_staff public.staff%rowtype;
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
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then
    raise exception using errcode='42501',message='STAFF_NOT_FOUND';
  end if;

  select * into v_policy from public.attendance_policies where business_id=v_staff.business_id;

  -- The session to close is the OPEN one, not "today's row". This is what makes
  -- an overnight shift closable: the row is dated to the check-in day.
  select * into v_record
    from public.attendance_records
   where staff_id=v_staff.id
     and check_in_at is not null
     and check_out_at is null
   order by date desc
   limit 1
   for update;

  if v_record.id is null then
    -- Nothing open. A repeat clock-out on a session closed moments ago is
    -- idempotent (double-tap, or a retry after a failed request), so the caller
    -- gets the same attendance_id instead of a misleading error.
    --
    -- This must NOT be keyed on today's date: an overnight shift closes a row
    -- dated to the check-in day, so a date-keyed lookup raises NOT_CLOCKED_IN
    -- for exactly the shift this migration exists to fix. Bounded by
    -- v_max_hours so a session closed days ago is reported honestly as
    -- "not clocked in" rather than as a duplicate.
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

  return jsonb_build_object(
    'ok',true,'duplicate',false,'attendance_id',v_record.id,
    'event_id',coalesce(v_event_id,p_client_event_id),
    'work_hours',v_record.work_hours,
    'verification_status',v_record.verification_status,
    'verification_reason',v_record.verification_reason
  );
end; $$;

revoke all on function public.clock_out_staff(numeric,numeric,numeric,text,text,uuid) from public,anon;
grant execute on function public.clock_out_staff(numeric,numeric,numeric,text,text,uuid) to authenticated;
grant execute on function public.attendance_max_session_hours() to authenticated;

notify pgrst,'reload schema';
