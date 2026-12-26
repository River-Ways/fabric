-- Close anonymous tenant-table access and make appointment creation an
-- authenticated, tenant-scoped staff operation. Public booking must use a
-- separately designed, abuse-protected endpoint; it must not read tenant
-- tables or create client/appointment rows directly.
--
-- This migration formalizes the RLS posture in the migration chain. It does
-- not mutate production by itself; it is applied only through the reviewed
-- database release process.

-- Explicit anonymous revocations are kept per verb so the public-surface
-- governance audit can prove the intended boundary.
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM anon;

REVOKE ALL PRIVILEGES ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.clients FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.services FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.staff FROM anon, PUBLIC;

-- Remove non-DML powers that authenticated application users do not need.
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.appointments FROM authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.businesses FROM authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.clients FROM authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.services FROM authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.staff FROM authenticated;

-- Restore only the application DML grants. RLS remains the tenant boundary.
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.appointments TO authenticated;
GRANT SELECT, UPDATE ON TABLE public.businesses TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.clients TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.services TO authenticated;
-- Replace any table-wide staff SELECT with the approved directory
-- projection. HR-sensitive and lifecycle columns remain inaccessible through
-- ordinary PostgREST row reads.
REVOKE SELECT ON TABLE public.staff FROM authenticated;
REVOKE SELECT (date_of_birth, emergency_contact)
  ON TABLE public.staff FROM authenticated;
GRANT SELECT (
  id, business_id, user_id, name, email, role, created_at, updated_at,
  full_name, job_title, active, is_active, phone, department, avatar_url,
  is_beta_tester, onboarding_completed, bio, hobbies, location, pronouns,
  active_role, member_kind
) ON TABLE public.staff TO authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.staff TO authenticated;

-- Sensitive HR values are exposed only through narrowly scoped projections.
CREATE OR REPLACE FUNCTION public.staff_visible_birthdays()
RETURNS TABLE (
  staff_id uuid,
  display_name text,
  department text,
  avatar_url text,
  birth_month integer,
  birth_day integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT s.id,
         COALESCE(NULLIF(s.full_name, ''), s.name),
         s.department,
         s.avatar_url,
         EXTRACT(MONTH FROM s.date_of_birth)::integer,
         EXTRACT(DAY FROM s.date_of_birth)::integer
  FROM public.staff s
  WHERE s.date_of_birth IS NOT NULL
    AND s.business_id IN (
      SELECT accessible.business_id
      FROM public.get_current_accessible_businesses() accessible
    );
$function$;

CREATE OR REPLACE FUNCTION public.staff_hr_sensitive(p_staff_id uuid)
RETURNS TABLE (date_of_birth date, emergency_contact text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT s.date_of_birth, s.emergency_contact
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND (
      s.user_id = auth.uid()
      OR EXISTS (
        SELECT 1
        FROM public.get_current_accessible_businesses() accessible
        WHERE accessible.business_id = s.business_id
          AND accessible.access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
      )
    );
$function$;

REVOKE ALL ON FUNCTION public.staff_visible_birthdays() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.staff_hr_sensitive(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_visible_birthdays() TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_hr_sensitive(uuid) TO authenticated;

-- Businesses are readable only to the current user's accessible tenants.
DROP POLICY IF EXISTS "businesses_own_select" ON public.businesses;
CREATE POLICY "businesses_own_select" ON public.businesses
  FOR SELECT TO authenticated
  USING (id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

DROP POLICY IF EXISTS "businesses_own_update" ON public.businesses;
CREATE POLICY "businesses_own_update" ON public.businesses
  FOR UPDATE TO authenticated
  USING (
    id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  )
  WITH CHECK (
    id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  );

-- Staff directory access is authenticated and tenant-scoped. Only business
-- owners/admins and organization group owners/admins can manage staff rows.
DROP POLICY IF EXISTS "staff_business_select" ON public.staff;
CREATE POLICY "staff_business_select" ON public.staff
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

DROP POLICY IF EXISTS "staff_self_update" ON public.staff;
CREATE POLICY "staff_self_update" ON public.staff
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "staff_admin_manage" ON public.staff;
CREATE POLICY "staff_admin_manage" ON public.staff
  FOR ALL TO authenticated
  USING (
    business_id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  );

-- A staff member may edit their own profile, but must not be able to
-- promote themselves, change tenant membership, alter lifecycle authority,
-- or deactivate/activate their own account through the broad UPDATE policy.
CREATE OR REPLACE FUNCTION public.guard_staff_self_profile_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  -- Even an owner/admin cannot change their own authority or tenant
  -- membership. A different authorized member must make those changes.
  IF auth.uid() IS NOT NULL AND auth.uid() = OLD.user_id THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id
       OR NEW.user_id IS DISTINCT FROM OLD.user_id
       OR NEW.name IS DISTINCT FROM OLD.name
       OR NEW.email IS DISTINCT FROM OLD.email
       OR NEW.role IS DISTINCT FROM OLD.role
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.updated_at IS DISTINCT FROM OLD.updated_at
       OR NEW.is_active IS DISTINCT FROM OLD.is_active
       OR (to_jsonb(NEW) -> 'deactivated_at') IS DISTINCT FROM (to_jsonb(OLD) -> 'deactivated_at')
       OR (to_jsonb(NEW) -> 'deactivated_by') IS DISTINCT FROM (to_jsonb(OLD) -> 'deactivated_by')
       OR (to_jsonb(NEW) -> 'deactivation_reason') IS DISTINCT FROM (to_jsonb(OLD) -> 'deactivation_reason')
       OR NEW.active IS DISTINCT FROM OLD.active
       OR NEW.member_kind IS DISTINCT FROM OLD.member_kind
       OR NEW.is_beta_tester IS DISTINCT FROM OLD.is_beta_tester
       OR NEW.onboarding_completed IS DISTINCT FROM OLD.onboarding_completed
       OR NEW.active_role IS DISTINCT FROM OLD.active_role
    THEN
      RAISE EXCEPTION 'staff cannot change protected membership or lifecycle fields'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS guard_staff_self_profile_update ON public.staff;
CREATE TRIGGER guard_staff_self_profile_update
  BEFORE UPDATE ON public.staff
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_staff_self_profile_update();

REVOKE ALL ON FUNCTION public.guard_staff_self_profile_update() FROM PUBLIC, anon, authenticated;

-- Client records are never public. The public INSERT/UPDATE policies were
-- created for the old unauthenticated booking page and are no longer valid.
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_business_select" ON public.clients;
CREATE POLICY "clients_business_select" ON public.clients
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

DROP POLICY IF EXISTS "clients_business_modify" ON public.clients;
CREATE POLICY "clients_business_modify" ON public.clients
  FOR ALL TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

-- Active services are not globally enumerable. Public catalog data will be
-- exposed only through a future business-scoped, minimal-field endpoint.
DROP POLICY IF EXISTS "services_business_select" ON public.services;
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

DROP POLICY IF EXISTS "services_business_modify" ON public.services;
CREATE POLICY "services_business_modify" ON public.services
  FOR ALL TO authenticated
  USING (
    business_id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'manager', 'group_owner', 'group_admin')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT business_id
      FROM public.get_current_accessible_businesses()
      WHERE access_role IN ('owner', 'admin', 'manager', 'group_owner', 'group_admin')
    )
  );

-- Appointment rows and booking references are private to authenticated
-- members of the relevant business. No public reference-number enumeration.
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_business_select" ON public.appointments;
CREATE POLICY "appointments_business_select" ON public.appointments
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

DROP POLICY IF EXISTS "appointments_business_modify" ON public.appointments;
CREATE POLICY "appointments_business_modify" ON public.appointments
  FOR ALL TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_accessible_businesses()));

-- Harden the existing staff booking RPC. It remains unavailable to anon and
-- now checks tenant membership, staff assignment, input bounds, working hours,
-- and concurrency before it writes any customer or appointment row.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_name text,
  p_email text,
  p_start_time timestamptz,
  p_phone text DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (booking_reference text, appointment_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_business_id uuid;
  v_timezone text;
  v_duration integer;
  v_client_id uuid;
  v_end timestamptz;
  v_local_start timestamp without time zone;
  v_local_end timestamp without time zone;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_business_slug IS NULL OR btrim(p_business_slug) = ''
     OR p_name IS NULL OR btrim(p_name) = ''
     OR char_length(btrim(p_name)) > 160
     OR p_email IS NULL OR btrim(p_email) = ''
     OR char_length(btrim(p_email)) > 254
     OR btrim(p_email) !~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     OR (p_phone IS NOT NULL AND char_length(p_phone) > 40)
     OR (p_notes IS NOT NULL AND char_length(p_notes) > 2000) THEN
    RAISE EXCEPTION 'booking details are invalid' USING ERRCODE = '22023';
  END IF;

  SELECT b.id, COALESCE(NULLIF(b.timezone, ''), 'UTC')
    INTO v_business_id, v_timezone
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug));

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.get_current_accessible_businesses() accessible
    WHERE accessible.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'business access denied' USING ERRCODE = '42501';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active = TRUE;

  IF NOT FOUND OR v_duration IS NULL OR v_duration < 5 OR v_duration > 480 THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, TRUE) = TRUE
  ) THEN
    RAISE EXCEPTION 'staff member not available for this business' USING ERRCODE = '22023';
  END IF;

  IF p_start_time IS NULL
     OR p_start_time <= now()
     OR p_start_time > now() + interval '90 days' THEN
    RAISE EXCEPTION 'appointment time must be within the next 90 days' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => v_duration);
  v_local_start := p_start_time AT TIME ZONE v_timezone;
  v_local_end := v_end AT TIME ZONE v_timezone;

  IF extract(isodow FROM v_local_start) NOT BETWEEN 1 AND 5
     OR v_local_start::time < time '09:00'
     OR v_local_end::date <> v_local_start::date
     OR v_local_end::time > time '17:00'
     OR extract(minute FROM v_local_start)::integer NOT IN (0, 30)
     OR extract(second FROM v_local_start) <> 0 THEN
    RAISE EXCEPTION 'appointment time is outside business booking hours' USING ERRCODE = '22023';
  END IF;

  -- Serialize bookings for a business/day so concurrent requests cannot
  -- both pass the overlap check for the same slot.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(v_business_id::text || ':' || v_local_start::date::text, 0)
  );

  IF EXISTS (
    SELECT 1
    FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end
      AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.clients (business_id, name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(COALESCE(p_phone, '')), ''))
  ON CONFLICT (business_id, email)
  DO UPDATE SET
    name = EXCLUDED.name,
    phone = COALESCE(EXCLUDED.phone, public.clients.phone)
  RETURNING id INTO v_client_id;

  v_ref := 'APT-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  INSERT INTO public.appointments (
    business_id, client_id, service_id, staff_id,
    start_time, end_time, status, notes, booking_reference
  )
  VALUES (
    v_business_id, v_client_id, p_service_id, p_staff_id,
    p_start_time, v_end, 'confirmed', NULLIF(btrim(COALESCE(p_notes, '')), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$function$;

COMMENT ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)
  IS 'Authenticated staff booking only. Verifies accessible business membership and active service/staff, bounds inputs and booking horizon, enforces business hours, serializes slot checks, and writes client/appointment atomically.';

REVOKE EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
