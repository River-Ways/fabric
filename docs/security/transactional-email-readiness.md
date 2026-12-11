# Transactional email production readiness

## Live evidence collected 4 Dec 2026 (read-only)

- `transactional_email_templates` has no rows for `welcome` or `invite` (the table was empty when checked).
- `email_events` has no rows.
- `queue_email(...)` returns NULL when the requested template is absent or inactive, so the onboarding code intentionally treats the missing template as a non-blocking delivery failure.
- The live function ACL denies EXECUTE to `authenticated` and grants it to `service_role`. This is retained as the safe boundary: the browser must call the new `queue-transactional-email` Edge Function, which verifies the Supabase user, active business membership, role, invitation token and recipient before calling the RPC with the service key. The new function source is in the PR but is not deployed.
- The `email_events_fanout` trigger calls `email-service` using the Postgres settings `app.avenize_edge_url` and `app.avenize_service_key`. Both settings were absent in the read-only check.
- The `avenize-email-service-recovery` cron job exists on a five-minute schedule, but it only calls the worker when Vault contains `email_service_cron_secret`. That Vault secret was absent in the read-only check.
- The worker code also requires the Edge Function secret `RESEND_API_KEY`. Edge Function secret values were not inspected; their presence is not certified here.

## Review-only template SQL

See `transactional-email-templates.sql`. It inserts the two canonical onboarding templates and activates existing rows without overwriting customized copy. The queue RPC remains service-role-only; `queue-transactional-email` is the authenticated boundary. The template SQL is a review artifact, not a migration, and was not executed.

## Required operator work before real onboarding

1. Review and deploy the new `queue-transactional-email` Edge Function after verifying anonymous requests are rejected, authenticated users can queue only for their own active business, invitations are checked against the database, and owner/admin can queue any supported invite role and managers can queue only staff/team_lead invitations. Keep direct `queue_email` EXECUTE denied to anon/authenticated.
2. Confirm the approved sending provider and verified sender domain. The current worker is Resend-backed; this does not satisfy a self-owned mail-infrastructure requirement.
3. Add the provider API key as an Edge Function secret named `RESEND_API_KEY` and configure `EMAIL_FROM` to an authenticated sender address. Do not put either value in frontend config, repository files or chat.
4. Provision `email_service_cron_secret` in Supabase Vault using the approved secret-management process, then verify the scheduled worker can authenticate.
5. Configure the database fanout settings or explicitly rely on the cron recovery path. Do not store the service-role key in ordinary application tables or expose it to clients.
6. Convert the reviewed template SQL into a new Supabase CLI-generated migration. Never edit an already-applied migration.
7. Send one controlled test to an operator-owned mailbox; verify queue row, provider message ID, delivery webhook, final status, retry behavior and bounce/complaint handling.
8. Verify the welcome and invitation journeys independently, including a real invite acceptance and the no-email/manual-link fallback.
9. Implement and verify the broader 3,000 outbound emails/user/month quota across all transactional and campaign email types; the current 100/hour onboarding limit is not a substitute.

## Release boundary

Until those checks pass, signup and invitation creation can succeed while email delivery remains unavailable. Do not describe email as operational, and do not use a fake successful delivery status. No secrets, provider settings, templates, migrations or customer emails were changed by this investigation.

## Auth CAPTCHA rollout (Cloudflare Turnstile)

The web client now supports the same Turnstile proof on all three Supabase Auth password flows:
- Email/password sign-up (auth.signUp)
- Email/password sign-in (auth.signInWithPassword)
- Password reset (auth.resetPasswordForEmail)

The widget is enabled only when the public build variable VITE_TURNSTILE_SITE_KEY is present. Configure the matching private Turnstile secret in Supabase Dashboard → Authentication → Bot and Abuse Protection, select Cloudflare Turnstile, and enable CAPTCHA protection. Add the site key as the VITE_TURNSTILE_SITE_KEY GitHub Actions secret so both preview and production builds receive it. The secret key must remain in Supabase Auth configuration and must never be placed in a VITE_* variable.

Before enabling Supabase CAPTCHA enforcement, verify the complete sign-up, sign-in, and password-reset journeys on a non-production Supabase project with the real Turnstile widget. The app deliberately blocks the three password actions when a site key is configured but no valid token has been issued. A missing site key leaves the existing Auth journeys unchanged; it does not mean CAPTCHA enforcement is active. OAuth and passkey flows are separate and are not represented as CAPTCHA-protected by this integration.

The Cloudflare Worker CSP permits only the Turnstile script and challenge frame origins required by the widget. The widget token is single-use: it is cleared and the challenge reset after every Auth request, and expired/error callbacks clear the token.

