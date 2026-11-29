-- ===========================================================================
-- Time entry writer repair: both write paths failed on every call.
-- ===========================================================================
--
-- MEASURED on PostgreSQL 17, full migration chain, as `authenticated` with a
-- real staff row. Neither path could write a single row:
--
--   select start_time_tracking('live timer', null, null);
--   ERROR:  null value in column "start_time" of relation "time_entries"
--           violates not-null constraint
--
--   select add_manual_time_entry('manual', now() - interval '1 hour', now(),
--                                true, '{}');
--   ERROR:  null value in column "date" of relation "time_entries"
--           violates not-null constraint
--
-- So `time_entries` was write-only-by-accident: nothing could insert, the live
-- timer could never start, manual time could never be recorded, and no
-- timesheet could ever accumulate an entry to submit. The stop path returned
-- 0 minutes because it had nothing to stop.
--
-- Two independent causes, both a schema/writer drift of the same shape: a
-- column became NOT NULL (or was added NOT NULL) after the writer was written,
-- and `CREATE TABLE IF NOT EXISTS` meant the later definition never landed.
--
--   * start_time  -- NOT NULL since 018_time_tracking.sql, but
--                    start_time_tracking() never lists it in its INSERT.
--   * date        -- added NOT NULL by 20261008200500_shadowed_column_repair.sql
--                    (the 998 shadowed-column reconcile), which neither writer
--                    was updated for.
--   * hours       -- same migration, same reason. `hours` is redundant with the
--                    GENERATED `duration_minutes`, is read by no function, and
--                    was set NOT NULL by a repair that found zero NULL rows only
--                    because the table was empty. It is populated rather than
--                    dropped: dropping a NOT NULL constraint that the
--                    reconciliation deliberately added is a separate decision,
--                    and writing the value is the smaller change.
--
-- The fix populates both columns from data the writer already has, rather than
-- relaxing the constraints: start_time is the entry's start by definition, and
-- `date` is the local calendar day of that start. Making the columns nullable
-- would "fix" the insert while silently permitting time entries with no start
-- time, which is the thing the constraint exists to prevent.
--
-- Also adds the missing single-open-timer invariant. start_time_tracking stops
-- active entries before inserting, which is correct sequentially but not under
-- concurrency: two sessions starting at once both see no active row and both
-- insert. A partial unique index makes the database enforce it. The function
-- additionally takes a row lock on the staff row so the stop-then-insert is
-- serialised rather than relying on the index to abort a legitimate start.
--
-- The predicate is `status = 'active' AND end_time IS NULL`, not merely
-- `status = 'active'`. A RUNNING timer is precisely an entry with no end time;
-- a row can legitimately carry status='active' while already having an end_time
-- (a completed entry whose status was not flipped, which
-- tests/database/48_timesheet_lock_closure.sql constructs deliberately to test
-- draft-timesheet recompute). Keying only on status would reject that
-- legitimate row, and an over-broad constraint that blocks correct work is a
-- worse outcome than the race it closes. The narrow predicate still catches the
-- real race, because both racing inserts write end_time = NULL.
--
-- Idempotent, and guarded so it applies on a chain without these objects.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. start_time_tracking: populate start_time and date.
-- ---------------------------------------------------------------------------
do $tt1$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'start_time_tracking';

  if v_src is null then
    raise notice 'start_time_tracking absent, skipped';
  elsif v_src ilike '%start_time%' and v_src ilike '%hours%' then
    raise notice 'start_time_tracking already populates its NOT NULL columns, left alone';
  else
    execute $ddl$
      create or replace function public.start_time_tracking(
        p_description text default null,
        p_task_id uuid default null,
        p_project_id uuid default null,
        p_tags text[] default '{}'::text[]
      )
      returns uuid
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_entry_id uuid;
        v_staff_id uuid;
        v_business_id uuid;
        v_start timestamptz := now();
      begin
        if auth.uid() is null then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        select s.id, s.business_id into v_staff_id, v_business_id
          from public.staff s
         where s.user_id = auth.uid()
         limit 1;

        if v_staff_id is null then
          raise exception 'No staff record for this user' using errcode = '42501';
        end if;

        -- Serialise concurrent starts for this staff member: without this,
        -- two sessions both find no active entry and both insert. The partial
        -- unique index below is the backstop; this lock keeps a legitimate
        -- start from failing on it.
        perform 1 from public.staff where id = v_staff_id for update;

        update public.time_entries
           set status = 'stopped', end_time = v_start
         where staff_id = v_staff_id and status = 'active';

        insert into public.time_entries (
          business_id, staff_id, task_id, project_id, description, tags,
          start_time, date, hours, status
        )
        values (
          v_business_id, v_staff_id, p_task_id, p_project_id, p_description,
          coalesce(p_tags, '{}'::text[]),
          v_start,
          (v_start at time zone 'UTC')::date,
          -- A running timer has zero elapsed hours so far; the stop path
          -- writes the real figure. NOT NULL is satisfied honestly rather
          -- than with a placeholder that would later read as worked time.
          0,
          'active'
        )
        returning id into v_entry_id;

        return v_entry_id;
      end;
      $body$;
    $ddl$;
    raise notice 'start_time_tracking repaired: start_time + date populated';
  end if;
end
$tt1$;

-- ---------------------------------------------------------------------------
-- 2. add_manual_time_entry: populate date from the supplied start_time.
-- ---------------------------------------------------------------------------
do $tt2$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'add_manual_time_entry';

  if v_src is null then
    raise notice 'add_manual_time_entry absent, skipped';
  -- \m...\M are word boundaries: ilike '%date%' also matches "update",
  -- so a body whose only "date" is `updated_at` would look correct.
  elsif v_src ~ '\mdate\M' and v_src ~ '\mhours\M' then
    raise notice 'add_manual_time_entry already populates its NOT NULL columns, left alone';
  else
    execute $ddl$
      create or replace function public.add_manual_time_entry(
        p_description text,
        p_start_time timestamptz,
        p_end_time timestamptz,
        p_billable boolean default true,
        p_tags text[] default '{}'::text[]
      )
      returns uuid
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_entry_id uuid;
        v_staff_id uuid;
        v_business_id uuid;
        v_start timestamptz := coalesce(p_start_time, now());
      begin
        if auth.uid() is null then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        if p_end_time is not null and p_end_time < v_start then
          raise exception 'End time cannot precede start time'
            using errcode = '22007';
        end if;

        select s.id, s.business_id into v_staff_id, v_business_id
          from public.staff s
         where s.user_id = auth.uid()
         limit 1;

        if v_staff_id is null then
          raise exception 'No staff record for this user' using errcode = '42501';
        end if;

        insert into public.time_entries (
          business_id, staff_id, description, start_time, end_time,
          date, hours, is_manual, billable, tags, status
        )
        values (
          v_business_id, v_staff_id, p_description, v_start, p_end_time,
          (v_start at time zone 'UTC')::date,
          -- Hours worked, rounded to the column's scale (NUMERIC(5,2)).
          -- NULL end_time means the entry is still open, so 0 is correct.
          case
            when p_end_time is null then 0
            else round((extract(epoch from (p_end_time - v_start)) / 3600.0)::numeric, 2)
          end,
          true, coalesce(p_billable, true), coalesce(p_tags, '{}'::text[]),
          'stopped'
        )
        returning id into v_entry_id;

        return v_entry_id;
      end;
      $body$;
    $ddl$;
    raise notice 'add_manual_time_entry repaired: date populated';
  end if;
end
$tt2$;

-- ---------------------------------------------------------------------------
-- 3. At most one RUNNING timer per staff member, enforced by the database.
--
-- Partial unique index over `status = 'active' AND end_time IS NULL`, i.e. rows
-- that represent a timer currently running. A staff member may hold any number
-- of finished entries.
-- ---------------------------------------------------------------------------
do $tt3$
declare
  v_dupes integer;
begin
  if to_regclass('public.time_entries') is null then
    raise notice 'time_entries absent, skipped';
    return;
  end if;

  -- An earlier revision of this file created a wider index keyed only on
  -- status='active'. Drop it: it constrains legitimate rows.
  drop index if exists public.uq_time_entries_one_active_per_staff;

  -- Close all but the most recent RUNNING entry per staff member.
  with ranked as (
    select id,
           row_number() over (
             partition by staff_id
             order by start_time desc nulls last, created_at desc nulls last
           ) as rn
      from public.time_entries
     where status = 'active' and end_time is null
  )
  update public.time_entries te
     set status = 'stopped',
         end_time = coalesce(te.end_time, now())
    from ranked r
   where te.id = r.id and r.rn > 1;

  get diagnostics v_dupes = row_count;

  if not exists (
    select 1 from pg_indexes
     where schemaname = 'public' and indexname = 'uq_time_entries_one_running_per_staff'
  ) then
    execute $ddl$
      create unique index uq_time_entries_one_running_per_staff
        on public.time_entries (staff_id)
        where status = 'active' and end_time is null
    $ddl$;
    raise notice 'single-running-timer index created (closed % duplicate(s) first)', v_dupes;
  else
    raise notice 'single-running-timer index already present';
  end if;
end
$tt3$;

-- ---------------------------------------------------------------------------
-- 4. Fail closed: assert the outcome.
-- ---------------------------------------------------------------------------
do $tt4$
declare
  v_bad text[] := '{}';
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'start_time_tracking';
  if v_src is not null
     and (v_src not ilike '%start_time%' or v_src not ilike '%hours%') then
    v_bad := v_bad || 'start_time_tracking still omits a NOT NULL column'::text;
  end if;

  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'add_manual_time_entry';
  if v_src is not null and v_src !~ '\mdate\M' then
    v_bad := v_bad || 'add_manual_time_entry still omits date'::text;
  end if;

  if v_src is not null and v_src !~ '\mhours\M' then
    v_bad := v_bad || 'add_manual_time_entry still omits hours'::text;
  end if;

  if not exists (
    select 1 from pg_indexes
     where schemaname = 'public' and indexname = 'uq_time_entries_one_running_per_staff'
  ) then
    v_bad := v_bad || 'single-running-timer index missing'::text;
  end if;

  if array_length(v_bad, 1) > 0 then
    raise exception 'time entry writer repair incomplete: %',
      array_to_string(v_bad, '; ');
  end if;

  raise notice 'time entry writer repair: assertions passed';
end
$tt4$;
