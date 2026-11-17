-- Close two HR workflow defects that made real customer actions impossible.
--
-- 1. attendance_records could not be written at all when a business had not
--    configured an attendance policy.
--
--    sync_legacy_attendance_writer (20260925143900) derives the local date for
--    a legacy check_in/check_out write with:
--
--      select coalesce(ap.timezone, 'Africa/Lagos') into v_timezone
--        from public.attendance_policies ap
--       where ap.business_id = coalesce(new.business_id, v_business_id)
--       limit 1;
--
--    SELECT ... INTO assigns NULL when the query matches no row, so on a
--    business with no attendance_policies row v_timezone became NULL despite
--    the 'Africa/Lagos' default. `v_now at time zone NULL` is NULL, so
--    new.date := NULL, and date is NOT NULL -> every legacy attendance insert
--    failed with 'null value in column "date"'. attendance_policies rows are
--    only created when a business configures its attendance policy, so this
--    hit exactly the businesses that had not configured one yet: their staff
--    could not check in through the HumanResources surface.
--
--    Measured on a freshly migrated database with a staff row and no policy:
--    insert -> 'null value in column "date" violates not-null constraint';
--    after inserting one attendance_policies row the same insert succeeded.
--
--    Fixed by re-asserting the default after the lookup, and by guaranteeing
--    date is populated even when check_in is absent (the canonical RPCs always
--    set date; the bridge should not depend on which legacy column arrives).
--
-- 2. leave_requests could not be created from the HumanResources surface.
--
--    leave_requests.business_id is NOT NULL (002_frontend_compat.sql). The
--    canonical LeaveManagement page supplies it; HumanResources.tsx inserted
--    without it and also sent days_requested, which is nullable, instead of
--    the required total_days (039_operations_backbone.sql). Both writes failed
--    with 'null value in column "business_id"'.
--
--    Fixed server-side, following the precedent already used for
--    departments/teams/announcements (enforce_tenant_insert_ownership,
--    20260914190000): derive business_id on insert from the referenced staff
--    row. Deriving it in the database rather than in one page means every
--    writer is safe, the value cannot be spoofed from the client, and no
--    authorization boundary changes - RLS still decides who may read and write
--    the row.
--
-- Idempotent: CREATE OR REPLACE + DROP TRIGGER IF EXISTS + guarded backfill.

-- ---------------------------------------------------------------------------
-- 1. attendance: preserve the timezone default, always populate date
-- ---------------------------------------------------------------------------

create or replace function public.sync_legacy_attendance_writer()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_business_id uuid;
  v_timezone text := 'Africa/Lagos';
  v_now timestamptz;
begin
  select s.business_id into v_business_id
    from public.staff s
   where s.id = new.staff_id
   limit 1;

  if v_business_id is null then
    raise exception 'Attendance must reference a valid business staff member.'
      using errcode = '42501';
  elsif new.business_id is null then
    new.business_id := v_business_id;
  elsif new.business_id is distinct from v_business_id then
    raise exception 'Attendance staff and business must match.'
      using errcode = '42501';
  end if;

  select ap.timezone into v_timezone
    from public.attendance_policies ap
   where ap.business_id = coalesce(new.business_id, v_business_id)
   limit 1;
  -- A business that has not configured an attendance policy has no row here,
  -- and SELECT ... INTO would otherwise leave this NULL and null out `date`.
  v_timezone := coalesce(v_timezone, 'Africa/Lagos');

  if tg_op = 'INSERT' and new.check_in_at is null and new.check_in is not null then
    v_now := clock_timestamp();
    new.check_in_at := v_now;
    new.date := (v_now at time zone v_timezone)::date;
    new.check_in := (v_now at time zone v_timezone)::time;
    new.server_received_at := coalesce(new.server_received_at, v_now);
  elsif tg_op = 'UPDATE' and new.check_in_at is null and new.check_in is distinct from old.check_in and new.check_in is not null then
    v_now := clock_timestamp();
    new.check_in_at := v_now;
    new.date := (v_now at time zone v_timezone)::date;
    new.check_in := (v_now at time zone v_timezone)::time;
    new.server_received_at := coalesce(new.server_received_at, v_now);
  end if;

  -- date is NOT NULL. Guarantee it regardless of which legacy columns arrived,
  -- so a caller that supplies only check_in (or neither) still succeeds.
  if new.date is null then
    new.date := (coalesce(new.check_in_at, clock_timestamp()) at time zone v_timezone)::date;
  end if;

  if tg_op = 'UPDATE' and new.check_out_at is null and new.check_out is distinct from old.check_out and new.check_out is not null then
    v_now := clock_timestamp();
    new.check_out_at := v_now;
    new.check_out := (v_now at time zone v_timezone)::time;
    if new.check_in_at is not null then
      new.work_hours := greatest(0, round((extract(epoch from (v_now - new.check_in_at)) / 3600.0)::numeric, 2));
    end if;
    new.server_received_at := coalesce(new.server_received_at, v_now);
  end if;

  return new;
end;
$$;

revoke all on function public.sync_legacy_attendance_writer() from public, anon, authenticated;

drop trigger if exists trg_sync_legacy_attendance_writer on public.attendance_records;
create trigger trg_sync_legacy_attendance_writer
before insert or update of business_id, date, check_in, check_out, check_in_at, check_out_at
on public.attendance_records
for each row execute function public.sync_legacy_attendance_writer();

-- ---------------------------------------------------------------------------
-- 2. leave_requests: derive business_id server-side on insert
-- ---------------------------------------------------------------------------

-- Repair any rows that predate the derivation (business_id is NOT NULL, so
-- these can only be rows written before the constraint, but be explicit).
update public.leave_requests lr
   set business_id = s.business_id
  from public.staff s
 where lr.staff_id = s.id
   and lr.business_id is null;

create or replace function public.bridge_leave_request_tenant()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_business_id uuid;
begin
  -- The referenced staff row is the authority for which business the request
  -- belongs to. Derive it when absent, and reject a supplied value that
  -- disagrees with it: RLS keys on business_id, so a mismatched pair would
  -- file a request against one business while pointing at another's staff and
  -- leave type. (Measured pre-existing before this migration: a staff member
  -- could insert an Acme request naming Beta's staff_id and leave_type_id.)
  select s.business_id into v_business_id
    from public.staff s
   where s.id = new.staff_id
   limit 1;

  if v_business_id is null then
    raise exception 'A leave request must reference a valid business staff member.'
      using errcode = '42501';
  elsif new.business_id is null then
    new.business_id := v_business_id;
  elsif new.business_id is distinct from v_business_id then
    raise exception 'A leave request must reference staff in the same business.'
      using errcode = '42501';
  end if;

  -- The FK proves that a leave type exists globally, not that it belongs to
  -- this tenant. Enforce the tenant relationship on insert and mutation.
  if new.leave_type_id is null or not exists (
    select 1 from public.leave_types lt
     where lt.id = new.leave_type_id
       and lt.business_id = v_business_id
  ) then
    raise exception 'A leave request must use a leave type from the same business.'
      using errcode = '42501';
  end if;

  -- The HumanResources surface sent days_requested; the canonical column is
  -- total_days. Accept either so the row is complete whichever the caller used.
  if new.total_days is null and new.days_requested is not null then
    new.total_days := new.days_requested;
  end if;

  if new.business_id is null then
    raise exception 'A leave request must belong to a business.' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.bridge_leave_request_tenant() from public, anon, authenticated;

drop trigger if exists trg_bridge_leave_request_tenant on public.leave_requests;
create trigger trg_bridge_leave_request_tenant
before insert or update of staff_id, business_id, leave_type_id, total_days, days_requested on public.leave_requests
for each row execute function public.bridge_leave_request_tenant();

notify pgrst, 'reload schema';
