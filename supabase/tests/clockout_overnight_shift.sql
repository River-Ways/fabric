-- Attendance clock-out — OVERNIGHT SHIFT regression (§28/§67).
--
-- WHY THIS EXISTS
-- clock_out_staff originally resolved the open session by
--     date = (now() AT TIME ZONE policy.timezone)::date
-- so a shift opened at 23:50 and closed at 00:10 looked up TODAY, found nothing,
-- and raised NOT_CLOCKED_IN. The session stayed open forever and the UI told the
-- user to check in again — the same user-visible symptom as the legacy-writer
-- defect, from a second independent cause. Fixed by
-- 20260923160000_attendance_overnight_shift_closure.sql, which falls back to the
-- most recent still-open session within a plausible shift window.
--
-- Two directions are asserted, because a fallback that is too greedy is as bad
-- as one that is too narrow:
--   A) an overnight session (opened yesterday) IS closable
--   B) an ancient abandoned session (30 days old) is NOT adopted
--
-- Run against a database with the migration chain applied:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/clockout_overnight_shift.sql
-- Verified passing on postgres:15 with the full 321-file chain applied.

\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
  v_org   uuid := 'a0000002-0000-0000-0000-000000000001';
  v_biz   uuid := 'b0000002-0000-0000-0000-000000000001';
  v_user  uuid := 'c0000002-0000-0000-0000-000000000001';
  v_staff uuid := 'd0000002-0000-0000-0000-000000000001';
  v_tz    text := 'Africa/Lagos';
  v_today date;
  v_res   jsonb;
  v_rec   public.attendance_records%rowtype;
  v_refused boolean;
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Overnight Trace Org')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_biz, 'Overnight Trace Biz', v_org)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES (v_user, 'overnight-trace@example.test')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
    VALUES (v_staff, v_biz, v_user, 'Overnight Staff', 'overnight-trace@example.test', 'owner', true)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.attendance_policies (business_id, timezone, work_start)
    VALUES (v_biz, v_tz, '09:00')
    ON CONFLICT (business_id) DO UPDATE SET timezone = EXCLUDED.timezone, work_start = EXCLUDED.work_start;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user::text, 'role', 'authenticated')::text, true);

  v_today := (now() AT TIME ZONE v_tz)::date;

  -- ---------- A) overnight shift: opened 23:50 yesterday, still open ----------
  INSERT INTO public.attendance_records
    (business_id, staff_id, date, check_in_at, status, verification_status)
  VALUES (v_biz, v_staff, v_today - 1,
          ((v_today - 1)::timestamp + time '23:50') AT TIME ZONE v_tz,
          'present', 'verified');

  v_res := public.clock_out_staff();

  IF v_res->>'ok' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'ASSERT FAILED: overnight clock-out did not succeed (%). The fallback to the previous day''s open session is missing.', v_res;
  END IF;

  SELECT * INTO v_rec FROM public.attendance_records
   WHERE staff_id = v_staff AND date = v_today - 1;

  IF v_rec.check_out_at IS NULL THEN
    RAISE EXCEPTION 'ASSERT FAILED: overnight session is still open after clock-out.';
  END IF;

  IF v_rec.work_hours IS NULL OR v_rec.work_hours <= 0 THEN
    RAISE EXCEPTION 'ASSERT FAILED: work_hours not computed for the overnight shift (got %).', v_rec.work_hours;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.attendance_events
     WHERE attendance_record_id = v_rec.id AND event_type = 'clock_out'
  ) THEN
    RAISE EXCEPTION 'ASSERT FAILED: no clock_out evidence row written for the overnight shift.';
  END IF;

  RAISE NOTICE 'A) overnight shift closed: work_hours=%', v_rec.work_hours;

  -- ---------- B) ancient abandoned session must NOT be adopted ----------
  DELETE FROM public.attendance_records
   WHERE staff_id = v_staff AND date = v_today;

  INSERT INTO public.attendance_records
    (business_id, staff_id, date, check_in_at, status, verification_status)
  VALUES (v_biz, v_staff, v_today - 30, now() - interval '30 days', 'present', 'verified');

  v_refused := false;
  BEGIN
    PERFORM public.clock_out_staff();
  EXCEPTION WHEN others THEN
    v_refused := true;
  END;

  IF NOT v_refused THEN
    RAISE EXCEPTION 'ASSERT FAILED: clock-out adopted a 30-day-old abandoned session. The fallback window is unbounded.';
  END IF;

  SELECT * INTO v_rec FROM public.attendance_records
   WHERE staff_id = v_staff AND date = v_today - 30;

  IF v_rec.check_out_at IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERT FAILED: the stale session was closed with a bogus work_hours value.';
  END IF;

  RAISE NOTICE 'B) stale 30-day session correctly refused and left untouched';

  -- ---------- C) the fallback must not let clock-in overwrite a real check-in ----------
  -- Adopting an open session in clock_in_staff means a second "Check in" press
  -- just after midnight now reaches that record. It must be reported as a
  -- duplicate rather than re-stamping check_in_at to 00:10, which would discard
  -- the genuine 23:50 start and inflate work_hours.
  DELETE FROM public.attendance_records
   WHERE staff_id = v_staff AND date IN (v_today, v_today - 1, v_today - 30);

  INSERT INTO public.attendance_records
    (business_id, staff_id, date, check_in_at, status, verification_status)
  VALUES (v_biz, v_staff, v_today - 1,
          ((v_today - 1)::timestamp + time '23:50') AT TIME ZONE v_tz,
          'present', 'verified');

  DECLARE
    v_before timestamptz;
    v_after  timestamptz;
  BEGIN
    SELECT check_in_at INTO v_before FROM public.attendance_records
     WHERE staff_id = v_staff AND date = v_today - 1;

    v_res := public.clock_in_staff();

    IF v_res->>'duplicate' IS DISTINCT FROM 'true' THEN
      RAISE EXCEPTION 'ASSERT FAILED: second clock-in was not reported as duplicate (%).', v_res;
    END IF;

    SELECT check_in_at INTO v_after FROM public.attendance_records
     WHERE staff_id = v_staff AND date = v_today - 1;

    IF v_after IS DISTINCT FROM v_before THEN
      RAISE EXCEPTION 'ASSERT FAILED: second clock-in OVERWROTE the original start (% -> %).', v_before, v_after;
    END IF;
  END;

  RAISE NOTICE 'C) second clock-in reported duplicate; original start preserved';

  RAISE NOTICE 'CLOCK-OUT OVERNIGHT TRACE: all assertions PASS';
END $$;

ROLLBACK;
