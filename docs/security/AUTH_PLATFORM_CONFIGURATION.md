# Supabase Auth platform security configuration

## Verified live state (2026-11-07)

- Supabase Security Advisor reports leaked-password protection disabled.
- No mandatory CAPTCHA/Turnstile configuration is asserted by the application.
- Password sign-in, signup and recovery use Supabase Auth endpoints directly.
- The application no longer calls client-writable email-keyed lockout RPCs. Those
  RPCs were removed from browser code after the lockout-poisoning review.
- Passkey ceremonies use the server-side `consume_auth_rate_limit` RPC with a
  hashed client-IP fingerprint. The service-role-only RPC is not callable by
  browser roles.
- Cloudflare Bot Fight Mode and Browser Check are enabled on the Avenize zone,
  but they do not replace CAPTCHA on the separate Supabase Auth hostname.

## Required project-level controls

1. Enable Supabase Auth CAPTCHA using Cloudflare Turnstile (or another supported
   provider). Configure both the provider secret in Supabase Auth and the
   matching public site key in the application. Do not enable a frontend-only
   widget without configuring server-side verification.
2. Enable leaked-password protection. Supabase documents this feature as
   available on the Pro plan and above; no plan change is authorized by this
   repository work.
3. Review Authentication > Rate Limits and set conservative quotas for
   signup, password recovery, OTP and verification endpoints. Supabase provides
   native IP and endpoint throttles; the exact project values were not exposed
   by the available read-only project connector.
4. Keep email confirmation enabled and require recent authentication/current
   password for password changes.
5. Recheck these settings after any Auth configuration change.
6. The repository adds a service-role-only hourly cleanup job for rate-limit state, retaining seven days and preserving active lockouts. This job is prepared but not scheduled in production until the migration is approved and applied.

## Why the browser does not implement its own lockout

A client-controlled email-keyed counter can be poisoned by an attacker to lock
out a victim. A browser must not be allowed to increment or reset another
user's lockout state. Password authentication therefore relies on Supabase
Auth's server-side throttling and CAPTCHA; custom passkey ceremonies use the
service-role, IP-fingerprinted rate limiter. No client-writable lockout fallback
is used.
