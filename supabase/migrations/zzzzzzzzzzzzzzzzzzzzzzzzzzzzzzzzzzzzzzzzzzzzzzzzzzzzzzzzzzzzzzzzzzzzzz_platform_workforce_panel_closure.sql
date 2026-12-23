-- ===========================================================================
-- Stage 2 closure — grant-order defence in depth
--
-- 998_create_all_missing_tables.sql ends with
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated
-- and sorts after every dated migration, so the REVOKEs written inside
-- 20261223140000_platform_workforce_panel.sql are undone by it. This file sorts
-- last (70 'z') and re-asserts them.
--
-- Authorization never depends on this file: each helper is only ever called
-- from inside a SECURITY DEFINER body, and each client-facing function checks
-- its own scope. This file closes the surface anyway, because a helper that is
-- directly callable is a capability nobody reviewed.
-- ===========================================================================

revoke all on function public.platform_employee_is_active(uuid) from public, anon, authenticated;
revoke all on function public.platform_heads_department(uuid) from public, anon, authenticated;
revoke all on function public.platform_supervises_department(uuid) from public, anon, authenticated;

-- The Stage 1 internal helpers, re-asserted here as well so the full set lives
-- in one readable place.
revoke all on function public.platform_scope_denied(text, text) from public, anon, authenticated;
revoke all on function public.record_platform_admin_audit(text, text, text, jsonb, jsonb, text, text, text, text, text) from public, anon, authenticated;

-- Client-facing Stage 2 RPCs stay callable by an authenticated session: the
-- scope check inside each body is the boundary, not the grant.
grant execute on function public.platform_workforce_directory() to authenticated;
grant execute on function public.platform_employee_detail(uuid) to authenticated;
grant execute on function public.platform_set_employee_profile(uuid, text, text, uuid) to authenticated;
grant execute on function public.platform_department_upsert(text, text, text, uuid, boolean) to authenticated;
grant execute on function public.platform_reactivate_employee(uuid, text) to authenticated;
grant execute on function public.platform_assignment_create(text, text, uuid, text, text, timestamptz, text, text, text, boolean, text, text) to authenticated;
grant execute on function public.platform_assignment_reassign(uuid, uuid, text) to authenticated;
grant execute on function public.platform_assignment_update(uuid, text, text, text) to authenticated;
grant execute on function public.platform_my_workspace() to authenticated;
grant execute on function public.platform_department_work(text) to authenticated;
grant execute on function public.platform_operations_overview() to authenticated;
grant execute on function public.platform_security_overview() to authenticated;
grant execute on function public.platform_analytics_overview() to authenticated;
grant execute on function public.platform_support_overview(text) to authenticated;
