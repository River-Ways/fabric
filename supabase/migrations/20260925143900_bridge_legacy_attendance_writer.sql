-- Bridge the legacy HumanResources attendance writer into the canonical timestamp state.
--
-- HumanResources.tsx still writes attendance_records.check_in/check_out directly,
-- while the canonical attendance RPCs use check_in_at/check_out_at. This bridge
-- keeps the current UI operational until that legacy surface is migrated to the
-- shared RPC client, without changing the canonical RPC contract.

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
  select s.business_id into v_business_id from public.staff s where s.id = new.staff_id limit 1;
  if new.business_id is null then new.business_id := v_business_id; end if;

  select coalesce(ap.timezone, 'Africa/Lagos') into v_timezone
    from public.attendance_policies ap
   where ap.business_id = coalesce(new.business_id, v_business_id)
   limit 1;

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

notify pgrst, 'reload schema';
