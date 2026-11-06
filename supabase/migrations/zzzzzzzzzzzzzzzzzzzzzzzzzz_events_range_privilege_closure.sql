-- ============================================================================
-- AVZ-26 ACHIEVEMENT 4 — least-privilege closure for get_events_in_range
-- ============================================================================
-- FOUND BY tests/database/49_events_range_authorization.sql, which is the
-- authorization regression the owner asked for after the return-type repair:
--
--   get_events_in_range is a tenant-scoped reader: it takes a p_business_id and
--   resolves the caller's membership. Its effective ACL is
--
--       {=X/postgres, postgres=X/postgres, service_role=X/postgres}
--
--   The leading `=X/postgres` is PostgreSQL's DEFAULT EXECUTE grant to PUBLIC,
--   so `anon` can call it. The function fails closed (assert_business_access
--   raises NOT_AUTHORIZED when there is no auth.uid()), so this is not an
--   exploitable leak — but an unauthenticated caller has no legitimate reason
--   to reach a tenant reader, and the repo already uses this exact closure
--   pattern in 20260909223500_production_rpc_surface_hardening_followup.sql.
--
--   A return-type repair DROPs and recreates the function, which is precisely
--   the moment a grant can be silently reverted to the PUBLIC default. This
--   file re-asserts the intended surface and sorts last (zz…) so the
--   998_create_all_missing_tables.sql blanket GRANT cannot override it.
--
-- Idempotent: REVOKE/GRANT are idempotent by nature.
-- ============================================================================

revoke execute on function public.get_events_in_range(uuid, timestamp with time zone, timestamp with time zone)
  from public, anon;

grant execute on function public.get_events_in_range(uuid, timestamp with time zone, timestamp with time zone)
  to authenticated, service_role;

-- Pin the search_path. This function is SECURITY DEFINER and resolves `events`
-- and `staff` unqualified, so an unpinned path is the classic definer hijack
-- shape: whoever controls an earlier schema on the caller's search_path could
-- shadow those relations. Not exploitable here — `authenticated` has no CREATE
-- on the database or on schema public, so it cannot insert a shadowing schema —
-- but every other definer in this chain pins it, and the next grant of schema
-- CREATE would silently reopen it. ALTER FUNCTION is used rather than a
-- drop/recreate so the ACL, owner and dependent objects above are untouched.
alter function public.get_events_in_range(uuid, timestamp with time zone, timestamp with time zone)
  set search_path = public, pg_temp;

comment on function public.get_events_in_range(uuid, timestamp with time zone, timestamp with time zone) is
  'AVZ-26: tenant-scoped events reader. EXECUTE is limited to authenticated (membership enforced '
  'inside via assert_business_access + get_current_staff) and service_role. PUBLIC/anon revoked.';
