-- Security regression: anonymous callers must not access tenant tables or
-- create appointments. Staff self-service updates must not change membership
-- or HR-sensitive fields.

DO $$
DECLARE
  v_function_definition text;
  v_trigger_is_definer boolean;
BEGIN
  IF has_table_privilege('anon', 'public.appointments', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'INSERT')
     OR has_table_privilege('anon', 'public.appointments', 'UPDATE')
     OR has_table_privilege('anon', 'public.appointments', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct privileges on appointments';
  END IF;

  IF has_table_privilege('anon', 'public.businesses', 'SELECT')
     OR has_table_privilege('anon', 'public.businesses', 'INSERT')
     OR has_table_privilege('anon', 'public.businesses', 'UPDATE')
     OR has_table_privilege('anon', 'public.businesses', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct privileges on businesses';
  END IF;

  IF has_table_privilege('anon', 'public.clients', 'SELECT')
     OR has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE')
     OR has_table_privilege('anon', 'public.clients', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct privileges on clients';
  END IF;

  IF has_table_privilege('anon', 'public.services', 'SELECT')
     OR has_table_privilege('anon', 'public.services', 'INSERT')
     OR has_table_privilege('anon', 'public.services', 'UPDATE')
     OR has_table_privilege('anon', 'public.services', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct privileges on services';
  END IF;

  IF has_table_privilege('anon', 'public.staff', 'SELECT')
     OR has_table_privilege('anon', 'public.staff', 'INSERT')
     OR has_table_privilege('anon', 'public.staff', 'UPDATE')
     OR has_table_privilege('anon', 'public.staff', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct privileges on staff';
  END IF;

  -- Ordinary members can read only the approved staff directory projection.
  -- HR-sensitive and lifecycle fields remain behind scoped functions.
  IF has_table_privilege('authenticated', 'public.staff', 'SELECT')
     OR has_column_privilege('authenticated', 'public.staff', 'date_of_birth', 'SELECT')
     OR has_column_privilege('authenticated', 'public.staff', 'emergency_contact', 'SELECT')
     THEN
    RAISE EXCEPTION 'authenticated has table-wide or sensitive-column SELECT on staff';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.staff', 'name', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated cannot read the approved staff directory name column';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.staff_visible_birthdays()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.staff_hr_sensitive(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.staff_visible_birthdays()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.staff_hr_sensitive(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'staff HR projection RPC grants are not correctly scoped';
  END IF;

  IF (
    SELECT count(*) FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('staff_visible_birthdays', 'staff_hr_sensitive')
      AND p.prosecdef
  ) <> 2 THEN
    RAISE EXCEPTION 'staff HR projection RPCs must both be SECURITY DEFINER';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('appointments', 'businesses', 'clients', 'services', 'staff')
      AND roles @> ARRAY['public']::name[]
  ) THEN
    RAISE EXCEPTION 'a tenant-table RLS policy still targets PUBLIC';
  END IF;

  IF has_function_privilege(
    'anon',
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon can execute the staff appointment booking RPC';
  END IF;

  SELECT pg_get_functiondef(
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure
  ) INTO v_function_definition;

  IF position('auth.uid()' IN v_function_definition) = 0
     OR position('get_current_accessible_businesses()' IN v_function_definition) = 0
     OR position('business_id, name, email, phone' IN v_function_definition) = 0 THEN
    RAISE EXCEPTION 'appointment booking RPC is missing authentication, tenant, or canonical client-schema checks';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'staff'
      AND t.tgname = 'guard_staff_self_profile_update'
      AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'staff self-update protection trigger is missing';
  END IF;

  SELECT p.prosecdef INTO v_trigger_is_definer
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'guard_staff_self_profile_update';

  IF v_trigger_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'staff self-update protection function must be SECURITY DEFINER';
  END IF;

  SELECT pg_get_functiondef(
    'public.guard_staff_self_profile_update()'::regprocedure
  ) INTO v_function_definition;

  IF position('NEW.onboarding_completed IS DISTINCT FROM OLD.onboarding_completed' IN v_function_definition) = 0
     OR position('NEW.name IS DISTINCT FROM OLD.name' IN v_function_definition) = 0
     OR position('NEW.role IS DISTINCT FROM OLD.role' IN v_function_definition) = 0
     OR position('NEW.business_id IS DISTINCT FROM OLD.business_id' IN v_function_definition) = 0 THEN
    RAISE EXCEPTION 'staff self-update guard does not protect profile authority and lifecycle fields';
  END IF;

  IF has_function_privilege('anon', 'public.guard_staff_self_profile_update()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.guard_staff_self_profile_update()', 'EXECUTE') THEN
    RAISE EXCEPTION 'application roles can execute the internal staff guard function directly';
  END IF;

  IF has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'context-graph writer execute grants are not service-role-only';
  END IF;

  IF has_function_privilege('anon', 'public.entity_relationship_endpoint_in_business(text,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.entity_relationship_endpoint_in_business(text,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.entity_relationship_endpoint_in_business(text,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'private context-graph tenant endpoint helper is exposed to application roles';
  END IF;
END;
$$;

SELECT 'anonymous tenant surface lockdown: passed' AS result;
