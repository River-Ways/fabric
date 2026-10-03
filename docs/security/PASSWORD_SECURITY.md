# Avenize Password Security Control

## Status

Avenize has an application-layer compromised-password control for the web authentication flows.

Supabase's hosted leaked-password protection remains unavailable on the current project plan. Supabase documents that its native control is available on Pro and above. Avenize therefore does not require a plan upgrade solely to obtain this control.

## Control

`src/lib/passwordSecurity.ts` uses the free Have I Been Pwned Pwned Passwords range API.

The browser:

1. hashes the password locally with SHA-1;
2. sends only the first five hash characters;
3. receives the matching suffix range;
4. compares the complete hash locally;
5. rejects the password when a breach match exists;
6. fails closed when the screening service cannot be reached.

The plaintext password and complete hash are never sent to HIBP.

## Covered flows

- Email signup through the shared Supabase client.
- Invitation-based account creation.
- Password changes from Profile/Security settings.
- Password reset completion.

## Verification

`tests/frontend/lib/passwordSecurity.test.ts` covers:

- hash-suffix parsing;
- k-anonymity prefix behavior;
- compromised-password rejection;
- fail-closed behavior when the screening service is unavailable.

This is a compensating application control, not a claim that the Supabase dashboard's native Pro-only setting is enabled.

## Operational note

If Avenize later moves to a Supabase plan that supports native leaked-password protection, the native control can be enabled as defense in depth. The application-layer check should remain unless there is a deliberate architectural decision to remove it.