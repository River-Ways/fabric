# Native MFA security control

Avenize uses Supabase Auth's native TOTP MFA factors. The former browser-only
`user_mfa` / `otpauth` flow is retired.

## Enforcement

- Security Settings enrolls, verifies, lists and removes native TOTP factors.
- Password login and OAuth/auth callbacks check the Authenticator Assurance
  Level (AAL).
- The authenticated application route checks AAL again before rendering.
- If Supabase reports `currentLevel = aal1` and `nextLevel = aal2`, the app
  requires a server-verified challenge before continuing.
- The challenge and factor secret are managed by Supabase Auth; Avenize does
  not store TOTP secrets in the application database.
- The legacy `public.user_mfa` table is empty in the inspected production
  database. A release migration removes client-role privileges and policies
  while retaining the table for schema compatibility.

## Important boundary

The application route gate protects normal browser navigation. It is not a
substitute for database/API enforcement. Sensitive database RPCs and RLS
policies must independently require the JWT `aal2` claim where the risk
warrants it. This is a separate release hardening task; do not claim global
AAL2 enforcement until that work is verified.

## Production evidence at preparation time

- Native Supabase MFA factors: 0 verified users in the inspected 43-user
  Auth population.
- Legacy `user_mfa` rows: 0.
- Supabase native TOTP APIs are documented as available on all projects.
- No production MFA enrollment, database migration, or application deployment
  was performed during preparation.

Owners and administrators should enroll an authenticator before AAL2 is made
mandatory for high-risk write operations. Prefer a second authenticator on a
separate device for recovery; Supabase native MFA does not provide the old
application-managed backup-code mechanism.
