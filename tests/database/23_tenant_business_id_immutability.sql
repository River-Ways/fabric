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
    'timesheets'
  ] LOOP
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
    RAISE EXCEPTION 'Tenant business_id mutation was not rejected';
  END IF;

  SELECT business_id INTO v_business_id
  FROM tenant_scope_trigger_probe
  WHERE id = 1;

  IF v_business_id <> 'b2770000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Tenant business_id changed despite the immutability trigger';
  END IF;

  RAISE NOTICE 'PASS: tenant business_id immutability function rejects cross-tenant reassignment';
END;
$behavior$;

ROLLBACK;
