-- Remove inherited and direct anonymous table privileges from tenant data.
-- Public appointment discovery and booking are provided only through the
-- narrow SECURITY DEFINER RPCs registered in the preceding migration.

REVOKE ALL PRIVILEGES ON TABLE
  public.businesses,
  public.services,
  public.staff,
  public.appointments,
  public.clients,
  public.user_xp
FROM anon, PUBLIC;

-- These policies were scoped to PUBLIC and relied on auth.uid() returning NULL
-- for anonymous requests. Keep the same membership checks, but scope them to
-- authenticated callers explicitly; public booking now uses the narrow RPCs.
ALTER POLICY businesses_own_select ON public.businesses TO authenticated;
ALTER POLICY appointments_business_modify ON public.appointments TO authenticated;
ALTER POLICY appointments_business_select ON public.appointments TO authenticated;
ALTER POLICY services_business_modify ON public.services TO authenticated;

-- The authenticated ALL policy already enforces user_id = auth.uid(). Remove
-- duplicate PUBLIC policies so anonymous callers have no policy surface.
DROP POLICY IF EXISTS user_xp_own_delete ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_insert ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_select ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_update ON public.user_xp;

NOTIFY pgrst, 'reload schema';
