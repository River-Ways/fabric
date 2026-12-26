-- Close anonymous access to tenant booking tables after moving the public
-- booking page to the two slug-scoped, least-data RPCs.
\set ON_ERROR_STOP on

DROP POLICY IF EXISTS appointments_public_select_by_ref ON public.appointments;
DROP POLICY IF EXISTS appointments_public_insert ON public.appointments;
DROP POLICY IF EXISTS clients_public_insert ON public.clients;
DROP POLICY IF EXISTS clients_public_update ON public.clients;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE SELECT ON TABLE public.appointments FROM anon;
    REVOKE INSERT ON TABLE public.appointments FROM anon;
    REVOKE SELECT ON TABLE public.businesses FROM anon;
    REVOKE INSERT ON TABLE public.clients FROM anon;
    REVOKE UPDATE ON TABLE public.clients FROM anon;
    REVOKE SELECT ON TABLE public.services FROM anon;
    REVOKE SELECT ON TABLE public.staff FROM anon;
  END IF;
END;
$$;

COMMENT ON TABLE public.appointments IS
  'Tenant appointment data is private. Anonymous booking uses slug-scoped public booking RPCs; client identity and booking references are not publicly selectable.';
COMMENT ON TABLE public.clients IS
  'Tenant client data is private. Anonymous booking creates/updates client records only inside book_appointment_by_slug.';
NOTIFY pgrst, 'reload schema';
