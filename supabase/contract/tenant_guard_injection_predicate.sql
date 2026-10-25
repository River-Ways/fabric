SELECT p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')'
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  AND p.proargnames @> ARRAY['p_business_id']::text[]
  AND p.prosrc NOT ILIKE '%assert_business_access%'
  AND p.prosrc NOT ILIKE '%is_business_member%'
  AND p.prosrc NOT ILIKE '%auth.uid()%'
  AND p.proname NOT IN ('get_public_profile', 'get_invite_info')
  AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
ORDER BY 1
