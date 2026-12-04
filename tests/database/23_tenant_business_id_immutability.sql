-- Verify every shared record table with a self/creator UPDATE policy has
-- an installed business_id immutability trigger, and exercise the shared
-- trigger function against a disposable probe table.
\set ON_ERROR_STOP on
BEGIN;

DO $installed$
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
    'onboarding_progress',
    'user_ai_memory',
    'user_goals',
    'user_learning',
    'user_pinned_items',
    'user_xp'
  ] LOOP
    -- Some production tenant keys are absent from the clean migration
    -- schema. A trigger is required exactly when the table has business_id.
    IF EXISTS (
      SELECT 1
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = v_table
        AND column_name = 'business_id'
    ) THEN
      v_trigger := 'tenant_business_id_immutable_' || v_table;
      IF NOT EXISTS (
        SELECT 1
        FROM pg_trigger t
        WHERE t.tgrelid = to_regclass(format('public.%I', v_table))
          AND t.tgname = v_trigger
          AND NOT t.tgisinternal
          AND pg_get_triggerdef(t.oid) ILIKE '%UPDATE OF business_id%'
      ) THEN
        RAISE EXCEPTION 'Missing business_id immutability trigger on public.%', v_table;
      END IF;
    END IF;
  END LOOP;
END;
$installed$;

CREATE TEMP TABLE tenant_scope_trigger_probe (
  id integer PRIMARY KEY,
  business_id uuid NOT NULL
);

CREATE TRIGGER tenant_scope_probe_guard
BEFORE UPDATE OF business_id ON tenant_scope_trigger_probe
FOR EACH ROW
EXECUTE FUNCTION public.prevent_business_id_transfer();

INSERT INTO tenant_scope_trigger_probe (id, business_id)
VALUES (1, 'b2770000-0000-4000-8000-000000000001');

GRANT SELECT, UPDATE ON tenant_scope_trigger_probe TO authenticated;
CREATE OR REPLACE FUNCTION public.test_tenant_scope_transfer_definer()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  UPDATE pg_temp.tenant_scope_trigger_probe
     SET business_id = 'b2770000-0000-4000-8000-000000000002'
   WHERE id = 1;
END;
$function$;
REVOKE ALL ON FUNCTION public.test_tenant_scope_transfer_definer() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.test_tenant_scope_transfer_definer() TO authenticated;
CREATE OR REPLACE FUNCTION public.test_tenant_scope_transfer_definer()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  UPDATE pg_temp.tenant_scope_trigger_probe
     SET business_id = 'b2770000-0000-4000-8000-000000000002'
   WHERE id = 1;
END;
$function$;
REVOKE ALL ON FUNCTION public.test_tenant_scope_transfer_definer() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.test_tenant_scope_transfer_definer() TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2770000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $behavior$
DECLARE
  v_rejected boolean := false;
  v_business_id uuid;
BEGIN
  BEGIN
    UPDATE tenant_scope_trigger_probe
    SET business_id = 'b2770000-0000-4000-8000-000000000002'
    WHERE id = 1;
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Authenticated tenant business_id mutation was not rejected';
  END IF;

  SELECT business_id INTO v_business_id
  FROM tenant_scope_trigger_probe
  WHERE id = 1;

  IF v_business_id <> 'b2770000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Tenant business_id changed despite the immutability trigger';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.test_tenant_scope_transfer_definer();
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'SECURITY DEFINER function bypassed authenticated tenant immutability';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.test_tenant_scope_transfer_definer();
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'SECURITY DEFINER function bypassed authenticated tenant immutability';
  END IF;

  RAISE NOTICE 'PASS: authenticated tenant business_id mutation is rejected';
END;
$behavior$;

RESET ROLE;
DROP FUNCTION public.test_tenant_scope_transfer_definer();

ROLLBACK;
