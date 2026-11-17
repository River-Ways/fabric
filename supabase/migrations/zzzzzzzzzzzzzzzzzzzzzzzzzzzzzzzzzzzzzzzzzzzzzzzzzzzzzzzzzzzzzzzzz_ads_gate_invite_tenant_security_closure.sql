-- Avenize Ads Gate closure: remove unsafe invite acceptance overloads and
-- prevent ordinary staff from enumerating tenant invitation tokens.
--
-- This is intentionally the last migration in this candidate chain. The
-- current tree's longest existing z-prefixed migration has 64 leading z's;
-- this 65-z filename sorts after it so no later grant/policy closure can undo
-- the invitation authorization boundary.
--
-- The browser uses only accept_invite(text,text), which verifies auth.uid()
-- against the invited email. Token discovery for invitees is provided by the
-- SECURITY DEFINER get_invite_info / validate_invite_token entrypoints.

DROP FUNCTION IF EXISTS public.accept_invite(text, text, uuid);
DROP FUNCTION IF EXISTS public.accept_invite(text, uuid, text, text, text);

DO $grants$
BEGIN
  IF to_regprocedure('public.accept_invite(text,text)') IS NULL THEN
    RAISE EXCEPTION 'Canonical public.accept_invite(text,text) is missing';
  END IF;
END
$grants$;

REVOKE ALL ON FUNCTION public.accept_invite(text, text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_invite(text, text) TO authenticated;

-- The legacy policy's trailing OR TRUE exposed invite tokens across tenants.
-- Keep the pending-invite predicate, but require an active owner/admin/manager
-- membership in the same business. Ordinary staff cannot enumerate tokens.
DROP POLICY IF EXISTS "Invites viewable by token or business" ON public.invites;
DROP POLICY IF EXISTS invites_select_tenant_scoped ON public.invites;
CREATE POLICY invites_select_tenant_scoped ON public.invites
  FOR SELECT TO authenticated
  USING (
    used = false
    AND (expires_at IS NULL OR expires_at > now())
    AND business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  );

-- Keep the generated contract-integrity record aligned with the one supported
-- browser signature. The seed migration may still contain the historical
-- overloads, so reconcile its metadata after the full chain has been applied.
DO $contract$
BEGIN
  IF to_regclass('public.integrity_rules') IS NOT NULL THEN
    UPDATE public.integrity_rules
       SET contract = jsonb_set(
             contract,
             '{signatures}',
             '["p_token text, p_staff_name text"]'::jsonb,
             true
           ),
           updated_at = now()
     WHERE rule_key = 'contract_function__accept_invite'
       AND contract IS NOT NULL;
  END IF;
END
$contract$;
