-- SECURITY RED TEAM — PAYMENT/ENTITLEMENT WRITE LOCKDOWN
-- business_entitlements is derived access state. Paid access is authoritative
-- from verified payment_transactions -> business_subscriptions -> trigger sync.
-- Authenticated users must never be able to directly insert/update/delete
-- entitlement rows, even if they are owner/admin. This prevents self-grant,
-- downgrade/upgrade, feature-flag, team-limit and trial-state tampering.
--
-- Direct reads remain available to authenticated staff through RLS policies.
-- Trusted settlement/admin workflows use service_role.

REVOKE INSERT, UPDATE, DELETE ON TABLE public.business_entitlements FROM authenticated;
REVOKE ALL ON TABLE public.business_entitlements FROM anon;
GRANT SELECT ON TABLE public.business_entitlements TO authenticated;
GRANT ALL ON TABLE public.business_entitlements TO service_role;

COMMENT ON TABLE public.business_entitlements IS
  'Derived access state. Authenticated clients are read-only; changes originate from trusted subscription/payment workflows.';