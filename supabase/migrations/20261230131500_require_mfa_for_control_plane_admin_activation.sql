-- Enforce MFA for every River Ways platform operator activated through the
-- service-role control-plane bridge. Customer/business roles never receive
-- access to this function; the bridge remains service_role-only.
--
-- The original bridge inserted mfa_required=false and did not upgrade existing
-- rows on reactivation. That contradicted the platform-admin AAL2 gate and
-- allowed the certification probe to activate an operator without MFA.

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
  -- SECURITY DEFINER changes current_user to the function owner. Authorize
  -- from the signed JWT role claim instead, which remains the caller identity.
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'unauthorized';
  END IF;

  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, true)
    ON CONFLICT (user_id)
    DO UPDATE SET
      active = true,
      mfa_required = true,
      updated_at = now();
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
