-- Control-plane-only bridge for production governance certification.
-- The live Riverways admin roster is protected in the platform schema and is
-- intentionally not exposed through the Data API. This narrowly-scoped RPC
-- lets the service-role CI identity provision/remove its disposable probe user
-- without exposing the roster to anon/authenticated clients.

CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid,
  p_active boolean DEFAULT true
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, platform, auth, pg_temp
AS $$
BEGIN
  IF current_user <> 'service_role' THEN
    RAISE EXCEPTION 'unauthorized';
  END IF;

  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, false)
    ON CONFLICT (user_id)
    DO UPDATE SET active = true, updated_at = now();
  ELSE
    UPDATE platform.riverways_admins
       SET active = false,
           updated_at = now()
     WHERE user_id = p_user_id;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  TO service_role;
