-- Attendance clock-out — end-to-end verification (§28 of the master mandate).
--
-- WHY THIS EXISTS
-- Clock-out was a live production defect with TWO writers:
--   * Attendance.tsx + AttendanceQuickAction.tsx called the canonical
--     `clock_in_staff` / `clock_out_staff` RPCs, which key off the TIMESTAMPTZ
--     columns `check_in_at` / `check_out_at`.
--   * HumanResources.tsx AttendanceTab wrote the LEGACY text columns
--     `check_in` / `check_out` directly.
-- `clock_out_staff` locates the open session by `check_in_at`, so a check-in
-- performed in the HR tab was invisible to it and clock-out raised
-- NOT_CLOCKED_IN. Fixing the button alone would not have fixed the defect —
-- the invariant is "one writer, one set of columns".
--
-- Run against a database with the migration chain applied:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/clockout_trace.sql
-- Every assertion raises on failure, so ON_ERROR_STOP turns any regression into
-- a non-zero exit. Verified passing on postgres:15 with the full chain applied.

\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
  v_org  uuid := 'a0000001-0000-0000-0000-000000000001';
  v_biz  uuid := 'b0000001-0000-0000-0000-000000000001';
  v_user uuid := 'c0000001-0000-0000-0000-000000000001';
  v_staff uuid := 'd0000001-0000-0000-0000-000000000001';
  v_payload jsonb;
  v_rec public.attendance_records%rowtype;
  v_in_events integer;
  v_out_events integer;
BEGIN
  -- ---------- fixtures ----------
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Clockout Trace Org')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_biz, 'Clockout Trace Biz', v_org)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES (v_user, 'clockout-trace@example.test')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
    VALUES (v_staff, v_biz, v_user, 'Trace Staff', 'clockout-trace@example.test', 'owner', true)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.attendance_policies (business_id) VALUES (v_biz)
    ON CONFLICT (business_id) DO NOTHING;

  -- act as that staff member (the RPCs are SECURITY DEFINER + auth.uid()-keyed)
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, false);

  -- ---------- 1. clock-out with no open session must be refused ----------
  BEGIN
    PERFORM public.clock_out_staff();
    RAISE EXCEPTION 'ASSERT FAILED: clock-out succeeded with no open session';
  EXCEPTION WHEN OTHERS THEN
    IF sqlerrm NOT LIKE '%NOT_CLOCKED_IN%' THEN
      RAISE EXCEPTION 'ASSERT FAILED: wrong refusal reason: %', sqlerrm;
    END IF;
  END;

  -- ---------- 2. clock in exactly once ----------
  v_payload := public.clock_in_staff();
  IF (v_payload->>'ok')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'ASSERT FAILED: clock_in_staff did not report ok: %', v_payload;
  END IF;
  IF (v_payload->>'duplicate')::boolean IS TRUE THEN
    RAISE EXCEPTION 'ASSERT FAILED: first clock-in reported duplicate';
  END IF;

  -- ---------- 3. the open session is findable by check_in_at ----------
  SELECT * INTO v_rec FROM public.attendance_records
   WHERE staff_id = v_staff AND date = (now() AT TIME ZONE 'Africa/Lagos')::date;
  IF v_rec.check_in_at IS NULL THEN
    RAISE EXCEPTION 'ASSERT FAILED: check_in_at not populated — clock_out_staff cannot find this session';
  END IF;
  IF v_rec.check_out_at IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERT FAILED: session already closed after clock-in';
  END IF;

  -- ---------- 4. clock out exactly once, closing the session ----------
  v_payload := public.clock_out_staff();
  IF (v_payload->>'ok')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'ASSERT FAILED: clock_out_staff did not report ok: %', v_payload;
  END IF;
  IF (v_payload->>'duplicate')::boolean IS TRUE THEN
    RAISE EXCEPTION 'ASSERT FAILED: first clock-out reported duplicate';
  END IF;

  SELECT * INTO v_rec FROM public.attendance_records
   WHERE staff_id = v_staff AND date = (now() AT TIME ZONE 'Africa/Lagos')::date;
  IF v_rec.check_out_at IS NULL THEN
    RAISE EXCEPTION 'ASSERT FAILED: check_out_at not persisted';
  END IF;
  IF v_rec.work_hours IS NULL OR v_rec.work_hours < 0 THEN
    RAISE EXCEPTION 'ASSERT FAILED: work_hours invalid: %', v_rec.work_hours;
  END IF;

  -- ---------- 5. evidence trail has exactly one event per transition ----------
  SELECT count(*) INTO v_in_events FROM public.attendance_events
   WHERE staff_id = v_staff AND event_type = 'clock_in';
  SELECT count(*) INTO v_out_events FROM public.attendance_events
   WHERE staff_id = v_staff AND event_type = 'clock_out';
  IF v_in_events <> 1 OR v_out_events <> 1 THEN
    RAISE EXCEPTION 'ASSERT FAILED: expected 1 clock_in + 1 clock_out event, got % / %',
      v_in_events, v_out_events;
  END IF;

  -- ---------- 6. a repeat clock-out is idempotent, never a double-close ----------
  v_payload := public.clock_out_staff();
  IF (v_payload->>'duplicate')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'ASSERT FAILED: repeat clock-out was not idempotent: %', v_payload;
  END IF;
  SELECT count(*) INTO v_out_events FROM public.attendance_events
   WHERE staff_id = v_staff AND event_type = 'clock_out';
  IF v_out_events <> 1 THEN
    RAISE EXCEPTION 'ASSERT FAILED: repeat clock-out wrote a second event (% rows)', v_out_events;
  END IF;

  RAISE NOTICE 'CLOCK-OUT TRACE: all 6 steps PASS';
END $$;

ROLLBACK;
