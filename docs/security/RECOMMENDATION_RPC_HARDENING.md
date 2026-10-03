# Recommendation RPC authorization hardening

Applied to the production Supabase project on 2026-10-03.

Database migration recorded by Supabase:
- version: 20261003124948
- name: 20261003140000_harden_recommendation_rpc_authorization

Hardened RPCs:
- acknowledge_recommendation(uuid, uuid)
- set_recommendation_decision(uuid, boolean, uuid)
- mark_recommendation_acted(uuid, text, uuid)
- record_recommendation_outcome(uuid, jsonb)

Controls:
- SECURITY DEFINER retained only where required for protected writes.
- public EXECUTE revoked.
- authenticated EXECUTE retained.
- claim business ownership is resolved server-side.
- acknowledge/set decision require the supplied staff ID to belong to the authenticated user and claim business.
- acted/outcome operations require the authenticated user to be active staff in the claim business.
- functions fail closed with the not-authorized-for-business error.

Verification:
- all four functions remain SECURITY DEFINER.
- all four have public EXECUTE = false.
- all four have authenticated EXECUTE = true.
- authorization checks are present in production definitions.

The remaining Supabase SECURITY DEFINER advisor findings are separate functions and were not mass-revoked because many are intentional API/auth/application RPC boundaries.
