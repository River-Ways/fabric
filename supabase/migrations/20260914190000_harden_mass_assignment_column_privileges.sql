-- Mass-assignment hardening: authenticated clients may only write fields that
-- the corresponding UI workflows are intended to control. Tenant identity,
-- authorship, lifecycle state and counters remain server/RPC controlled.
-- RLS remains the authoritative tenant/row authorization boundary.

-- Departments
REVOKE UPDATE (id, business_id, is_active) ON TABLE public.departments FROM anon, authenticated;
REVOKE INSERT (id, business_id, is_active) ON TABLE public.departments FROM anon, authenticated;
GRANT UPDATE (name, code, parent_id, head_id, color, description) ON TABLE public.departments TO authenticated;
GRANT INSERT (name, code, parent_id, head_id, color, description) ON TABLE public.departments TO authenticated;

-- Teams
REVOKE UPDATE (id, business_id, is_active) ON TABLE public.teams FROM anon, authenticated;
REVOKE INSERT (id, business_id, is_active) ON TABLE public.teams FROM anon, authenticated;
GRANT UPDATE (name, code, department_id, lead_id, color, description) ON TABLE public.teams TO authenticated;
GRANT INSERT (name, code, department_id, lead_id, color, description) ON TABLE public.teams TO authenticated;

-- Announcements: tenant, authorship, lifecycle and analytics fields are not
-- client-controlled, even if a caller attempts to mass-assign them.
REVOKE UPDATE (id, business_id, author_id, status, view_count, created_at) ON TABLE public.announcements FROM anon, authenticated;
REVOKE INSERT (id, business_id, author_id, status, view_count, created_at) ON TABLE public.announcements FROM anon, authenticated;
GRANT UPDATE (title, content, priority, target_type, target_ids, is_pinned, is_dismissible, start_date, end_date) ON TABLE public.announcements TO authenticated;
GRANT INSERT (title, content, priority, target_type, target_ids, is_pinned, is_dismissible, start_date, end_date) ON TABLE public.announcements TO authenticated;

COMMENT ON TABLE public.departments IS 'Tenant-scoped organization units; identity/lifecycle columns are server-controlled.';
COMMENT ON TABLE public.teams IS 'Tenant-scoped teams; identity/lifecycle columns are server-controlled.';
COMMENT ON TABLE public.announcements IS 'Tenant-scoped announcements; authorship/lifecycle/analytics columns are server-controlled.';
