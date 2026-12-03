-- ============================================================================
-- Support Command Centre - direct ticket write boundary
-- ============================================================================
-- 998_create_all_missing_tables.sql sorts after every timestamped migration and
-- ends with:
--   GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES ... TO authenticated;
-- A revoke inside 20261202140000_support_command_centre.sql therefore cannot
-- hold on a fresh chain. This file sorts after 998 and after the support helper
-- closure.
--
-- The lifecycle is owned by the SECURITY DEFINER RPCs. They run as the owner
-- and keep their table privileges. A signed-in member keeps SELECT and the one
-- direct column write the UI legitimately needs (satisfaction_rating); every
-- other direct write goes through the RPCs.

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
  ON public.tickets FROM PUBLIC, anon, authenticated;

-- The trusted server role retains the full table boundary needed by backend
-- workflows; browser roles remain limited to SELECT and satisfaction rating.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tickets TO service_role;

-- Replies are created only through support_case_reply, which derives the
-- sender identity from get_current_staff(). The 998 blanket grant runs later
-- than timestamped migrations, so this final migration reasserts the boundary.
REVOKE INSERT ON TABLE public.ticket_replies FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS "Replies create" ON public.ticket_replies;

DO $support_ticket_columns$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT a.attname
    FROM pg_attribute a
    WHERE a.attrelid = 'public.tickets'::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped
  LOOP
    EXECUTE format(
      'REVOKE INSERT (%I), UPDATE (%I) ON public.tickets FROM PUBLIC, anon, authenticated',
      r.attname, r.attname
    );
  END LOOP;
END
$support_ticket_columns$;

GRANT UPDATE (satisfaction_rating) ON public.tickets TO authenticated;

-- Ticket numbers are allocated only inside the SECURITY DEFINER case-create
-- RPC. Direct sequence access would let any signed-in user consume the shared
-- sequence without creating a case, so keep it server-owned.
REVOKE ALL ON SEQUENCE public.support_case_number_seq FROM PUBLIC, anon, authenticated;

DO $support_ticket_write_audit$
DECLARE
  r record;
BEGIN
  IF has_sequence_privilege('anon', 'public.support_case_number_seq', 'USAGE')
     OR has_sequence_privilege('anon', 'public.support_case_number_seq', 'SELECT')
     OR has_sequence_privilege('authenticated', 'public.support_case_number_seq', 'USAGE')
     OR has_sequence_privilege('authenticated', 'public.support_case_number_seq', 'SELECT')
     OR EXISTS (
       SELECT 1
       FROM pg_class c
       CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl, acldefault('S', c.relowner))) a
       WHERE c.oid = 'public.support_case_number_seq'::regclass
         AND a.grantee = 0
         AND a.privilege_type IN ('USAGE', 'SELECT')
     ) THEN
    RAISE EXCEPTION 'support ticket write boundary failed: browser roles or PUBLIC can consume ticket numbers directly';
  END IF;
  IF has_table_privilege('authenticated', 'public.ticket_replies', 'INSERT')
     OR has_table_privilege('anon', 'public.ticket_replies', 'INSERT')
     OR EXISTS (
       SELECT 1
       FROM pg_class c
       CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl, acldefault('r', c.relowner))) a
       WHERE c.oid = 'public.ticket_replies'::regclass
         AND a.grantee = 0
         AND a.privilege_type = 'INSERT'
     ) THEN
    RAISE EXCEPTION 'support reply write boundary failed: browser roles or PUBLIC retain direct INSERT';
  END IF;

  IF has_table_privilege('authenticated', 'public.tickets', 'INSERT')
     OR has_table_privilege('authenticated', 'public.tickets', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.tickets', 'DELETE')
     OR has_table_privilege('authenticated', 'public.tickets', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.tickets', 'REFERENCES')
     OR has_table_privilege('authenticated', 'public.tickets', 'TRIGGER') THEN
    RAISE EXCEPTION 'support ticket write boundary failed: authenticated retains a table-level write';
  END IF;

  FOR r IN
    SELECT a.attname
    FROM pg_attribute a
    WHERE a.attrelid = 'public.tickets'::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped
  LOOP
    IF r.attname <> 'satisfaction_rating'
       AND has_column_privilege('authenticated', 'public.tickets', r.attname, 'UPDATE') THEN
      RAISE EXCEPTION 'support ticket write boundary failed: authenticated can update column %', r.attname;
    END IF;
    IF has_column_privilege('authenticated', 'public.tickets', r.attname, 'INSERT') THEN
      RAISE EXCEPTION 'support ticket write boundary failed: authenticated can insert column %', r.attname;
    END IF;
    IF has_column_privilege('anon', 'public.tickets', r.attname, 'UPDATE')
       OR has_column_privilege('anon', 'public.tickets', r.attname, 'INSERT') THEN
      RAISE EXCEPTION 'support ticket write boundary failed: anon can write column %', r.attname;
    END IF;
  END LOOP;

  IF NOT has_column_privilege('authenticated', 'public.tickets', 'satisfaction_rating', 'UPDATE') THEN
    RAISE EXCEPTION 'support ticket write boundary failed: satisfaction_rating update is missing';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.tickets', 'SELECT') THEN
    RAISE EXCEPTION 'support ticket write boundary failed: authenticated lost SELECT';
  END IF;
  IF has_table_privilege('anon', 'public.tickets', 'INSERT')
     OR has_table_privilege('anon', 'public.tickets', 'UPDATE')
     OR has_table_privilege('anon', 'public.tickets', 'DELETE') THEN
    RAISE EXCEPTION 'support ticket write boundary failed: anon retains a write';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM pg_auth_members m
    JOIN pg_roles gr ON gr.oid = m.roleid
    WHERE m.member = 'authenticated'::regrole
      AND (has_table_privilege(gr.rolname, 'public.tickets', 'INSERT')
        OR has_table_privilege(gr.rolname, 'public.tickets', 'UPDATE')
        OR has_table_privilege(gr.rolname, 'public.tickets', 'DELETE'))
  ) THEN
    RAISE EXCEPTION 'support ticket write boundary failed: an inherited role grants a write';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM aclexplode((SELECT relacl FROM pg_class WHERE oid = 'public.tickets'::regclass)) a
    WHERE a.grantee = 0
      AND a.privilege_type IN ('INSERT', 'UPDATE', 'DELETE')
  ) THEN
    RAISE EXCEPTION 'support ticket write boundary failed: PUBLIC retains a table write';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_attribute a
    CROSS JOIN LATERAL aclexplode(a.attacl) x
    WHERE a.attrelid = 'public.tickets'::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped
      AND x.grantee = 0
      AND x.privilege_type IN ('INSERT', 'UPDATE')
  ) THEN
    RAISE EXCEPTION 'support ticket write boundary failed: PUBLIC retains a column write';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.tickets', 'INSERT')
     OR NOT has_table_privilege('service_role', 'public.tickets', 'UPDATE')
     OR NOT has_table_privilege('service_role', 'public.tickets', 'DELETE')
     OR NOT has_table_privilege('service_role', 'public.tickets', 'SELECT') THEN
    RAISE EXCEPTION 'support ticket write boundary failed: service_role lost a required privilege';
  END IF;
END
$support_ticket_write_audit$;

NOTIFY pgrst, 'reload schema';
