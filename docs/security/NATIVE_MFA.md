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
- A second release migration adds opt-in AAL2 restrictive policies to 58
  sensitive tables and AAL2 checks inside 13 high-impact SECURITY DEFINER
  mutation RPCs. Users without a verified factor retain existing access;
  users who enrol must use an AAL2 session for those resources and operations.

## Important boundary

The application route gate protects normal browser navigation. The prepared
AAL2 migration adds independent database enforcement for selected sensitive
resources and mutation RPCs. It has passed a production transaction rehearsal
and was rolled back; it has not been applied to production. Do not claim live
AAL2 database enforcement until the migration is released and independently
verified.

## Production evidence at preparation time

- Native Supabase MFA factors: 0 verified users in the inspected 43-user
  Auth population.
- Legacy `user_mfa` rows: 0.
- Supabase native TOTP APIs are documented as available on all projects.
- The 58-table / 13-RPC AAL2 migration, legacy MFA table lockdown, storage
  bucket lockdown and internal RPC execute lockdown all passed transaction
  rehearsals with rollback; no production database changes were persisted.
- No production MFA enrollment or application deployment was performed.

Owners and administrators should enroll an authenticator before AAL2 is made
mandatory for high-risk write operations. Prefer a second authenticator on a
separate device for recovery; Supabase native MFA does not provide the old
application-managed backup-code mechanism.
