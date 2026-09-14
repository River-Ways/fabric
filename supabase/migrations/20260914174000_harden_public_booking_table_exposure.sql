-- Public booking now reads through get_public_booking_context(). Do not leave
-- anonymous PostgREST access to tenant tables behind a public page contract.
-- Authenticated application users retain their existing RLS-scoped access.

REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

NOTIFY pgrst, 'reload schema';
