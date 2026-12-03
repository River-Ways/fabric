-- Freeze tenant ownership on records whose self/creator RLS policies also
-- permit updates. Without this guard, an owner predicate such as
-- staff_id = current user's staff row can remain true while business_id is
-- changed, transferring a shared record into another tenant.
--
-- This migration is additive: ordinary record fields remain editable.
CREATE OR REPLACE FUNCTION public.prevent_business_id_transfer()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  -- Trusted service-role and direct database maintenance workflows may perform
  -- controlled migrations/transfers. Browser roles (anon/authenticated) may not.
  IF auth.role() IS NULL OR auth.role() = 'service_role'
     OR current_user IN ('postgres', 'supabase_admin') THEN
    RETURN NEW;
  END IF;

  IF NEW.business_id IS DISTINCT FROM OLD.business_id THEN
    RAISE EXCEPTION
      'Record tenant scope is immutable; create a new record in the target business instead.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;

DO $install$
DECLARE
  v_table text;
  v_trigger text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'channels',
    'kb_spaces',
    'events',
    'meeting_chat_messages',
    'notifications',
    'time_blocks',
    'time_entries',
    'time_off_requests',
    'timesheets',
    -- User-owned, business-scoped records must not be retagged to another tenant.
    'onboarding_progress',
    'user_ai_memory',
    'user_goals',
    'user_learning',
    'user_pinned_items',
    'user_xp'
  ] LOOP
    -- Production has some legacy tenant keys that are not present in every
    -- clean migration-built schema. Install the guard only where the table
    -- and its business_id column actually exist; never make clean replay fail
    -- merely because a legacy tenant key is absent.
    IF to_regclass(format('public.%I', v_table)) IS NULL
       OR NOT EXISTS (
         SELECT 1
         FROM information_schema.columns
         WHERE table_schema = 'public'
           AND table_name = v_table
           AND column_name = 'business_id'
       ) THEN
      CONTINUE;
    END IF;

    v_trigger := 'tenant_business_id_immutable_' || v_table;
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', v_trigger, v_table);
    EXECUTE format(
      'CREATE TRIGGER %I BEFORE UPDATE OF business_id ON public.%I FOR EACH ROW EXECUTE FUNCTION public.prevent_business_id_transfer()',
      v_trigger,
      v_table
    );
  END LOOP;
END;
$install$;

COMMENT ON FUNCTION public.prevent_business_id_transfer()
IS 'Prevents authenticated self/creator update policies from transferring shared records between businesses by mutating business_id. Ordinary fields remain editable.';
