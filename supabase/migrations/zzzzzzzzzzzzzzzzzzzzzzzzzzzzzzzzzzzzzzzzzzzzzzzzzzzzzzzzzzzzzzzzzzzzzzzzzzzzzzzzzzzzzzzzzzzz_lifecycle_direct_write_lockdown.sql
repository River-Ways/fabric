-- Final lifecycle table ACL closure.
--
-- 998_create_all_missing_tables.sql grants broad table DML to authenticated.
-- The lifecycle tables intentionally expose reads through their tenant policy
-- and writes through SECURITY DEFINER lifecycle RPCs only. This migration runs
-- after the existing migration with a 91-character z prefix so that the blanket grant cannot
-- restore direct client writes.
--
-- Keep SELECT grants/policies intact. Revoking only DML preserves tenant-scoped
-- reads, while service_role and the table owner retain their existing access.

REVOKE INSERT, UPDATE, DELETE
ON TABLE public.business_activity_lifecycles,
         public.business_activity_intervals
FROM authenticated;

DO $assert$
DECLARE
  v_table regclass;
  v_privilege text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'public.business_activity_lifecycles'::regclass,
    'public.business_activity_intervals'::regclass
  ]
  LOOP
    FOREACH v_privilege IN ARRAY ARRAY['INSERT','UPDATE','DELETE']
    LOOP
      IF has_table_privilege('authenticated', v_table, v_privilege) THEN
        RAISE EXCEPTION 'authenticated retains direct % privilege on %',
          v_privilege, v_table;
      END IF;
    END LOOP;
  END LOOP;
END
$assert$;
