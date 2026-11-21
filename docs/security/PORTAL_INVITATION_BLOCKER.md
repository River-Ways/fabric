# Client portal invitation security blocker

The invitation-management UI and database invitation records exist, but the
recipient route `/portal/invite/:token` is not registered in the React
application. The current Worker serves the SPA shell for that path, but the SPA
has no matching route. There is also no deployed portal session-exchange page
or client-facing portal data surface.

Until that product flow exists:

- The Customer Portal UI keeps invitation creation, resend and token-copy
  controls disabled unless `VITE_PORTAL_INVITATIONS_ENABLED=true`.
- The `portal-invitation-send` Edge Function fails closed unless
  `PORTAL_INVITE_ACCEPTANCE_ENABLED=true`.
- Do not set either flag yet. No invitation email should be sent with a dead
  bearer link.
- The send function is still hardened: authenticated owner/admin/manager only,
  strict UUID input, IP and user rate limits, pending/unexpired invitation
  checks, fixed HTTPS app-origin allowlist, no token in email audit payload,
  and allowlisted CORS.
- The legacy `queue_portal_invitation_email` RPC is revoked from browser roles.
- `generate_portal_invitation` no longer depends on the missing
  `public.app_config` table; it has input bounds, per-user rate limiting and
  duplicate-pending protection. The returned path is relative to the intended
  route.
- `get_portal_invitation` remains service-role-only and requires a strict
  256-bit hexadecimal token.

Re-enable invitations only after implementing and testing the recipient route,
single-use acceptance, portal-session issuance/expiry/revocation, and the
permission-scoped client portal data APIs. The session token must remain in
session-scoped storage and must never be written to localStorage or logs.
