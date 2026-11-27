-- The meetings table has lifecycle-sensitive columns. Browser clients must
-- use the SECURITY DEFINER RPCs. Tenant RLS alone is not enough: a broad
-- business-member UPDATE policy would otherwise let any member change status,
-- host identity, or actual start/end timestamps directly.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.meetings FROM PUBLIC, anon, authenticated;

-- Keep read access through the existing tenant-scoped SELECT policy.
GRANT SELECT ON TABLE public.meetings TO authenticated;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.meetings', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meetings', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meetings', 'DELETE')
     OR has_table_privilege('anon', 'public.meetings', 'INSERT')
     OR has_table_privilege('anon', 'public.meetings', 'UPDATE')
     OR has_table_privilege('anon', 'public.meetings', 'DELETE') THEN
    RAISE EXCEPTION 'Browser roles retain direct write privileges on meetings';
  END IF;

  IF NOT has_function_privilege(
    'authenticated',
    'public.create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)',
    'EXECUTE'
  ) OR NOT has_function_privilege('authenticated', 'public.update_meeting_details(uuid,text,text,date,time,time,text,text,text)', 'EXECUTE')
    OR NOT has_function_privilege('authenticated', 'public.cancel_meeting(uuid)', 'EXECUTE')
    OR NOT has_function_privilege('authenticated', 'public.start_meeting(uuid)', 'EXECUTE')
    OR NOT has_function_privilege('authenticated', 'public.end_meeting(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role is missing a required meeting lifecycle RPC';
  END IF;
END
$verify$;

COMMENT ON TABLE public.meetings IS
  'Meeting records. Browser roles are read-only; create, edit, cancel, start, and end through authorized lifecycle RPCs.';
