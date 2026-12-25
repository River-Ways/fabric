-- Final legacy RPC hardening. The 26-character z-prefix sorts after the
-- repository's existing 25-character closure migrations, including the final
-- blanket/table grant and RPC-overload closures.
-- Final legacy RPC hardening. This intentionally uses a longer z-prefix
-- than the tenant RPC closure and export-authority migrations so it sorts
-- after the blanket function-grant migration and all earlier grant repairs.
-- Harden legacy SECURITY DEFINER writer RPCs and close portal invitation expiry.
--
-- The time-off and incident RPCs have no tenant/role authorization in their
-- original definitions and are not referenced by the current product client.
-- Keep them available to trusted server-side callers only.
REVOKE EXECUTE ON FUNCTION public.approve_time_off(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(uuid)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.acknowledge_incident(uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.acknowledge_incident(uuid, text)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.resolve_incident(uuid, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_incident(uuid, text, text)
  TO service_role;

COMMENT ON FUNCTION public.approve_time_off(uuid) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized leave approval flow.';
COMMENT ON FUNCTION public.acknowledge_incident(uuid, text) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized incident workflow.';
COMMENT ON FUNCTION public.resolve_incident(uuid, text, text) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized incident workflow.';

-- Portal invitation acceptance is intentionally available before login, but
-- its bearer token must be the generated 64-character token and must not be
-- expired. The previous definition checked only token + pending status.
CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token TEXT)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_invitation_id UUID;
BEGIN
  IF p_token IS NULL OR char_length(p_token) <> 64 THEN
    RETURN NULL;
  END IF;

  UPDATE public.portal_invitations
  SET
    status = 'accepted',
    accepted_at = now()
  WHERE token = p_token
    AND status = 'pending'
    AND expires_at > now()
  RETURNING id INTO v_invitation_id;

  RETURN v_invitation_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.accept_portal_invitation(text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_portal_invitation(text)
  TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.accept_portal_invitation(text) IS
  'Pre-auth portal bearer-token flow. Requires a 64-character token for a pending, unexpired invitation.';
