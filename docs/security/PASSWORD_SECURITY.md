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

## Enforcement boundary

The HIBP check runs in the Avenize client before the normal signup, password-reset completion, and in-app password-change calls. It is a compensating control only.

A caller can bypass browser code and call the Supabase Auth API directly with the public project URL and anon key. Therefore, this check does not guarantee that every password created for the project has been screened. It also does not remove the Supabase Security Advisor finding for native leaked-password protection.

Do not describe this client check as server-side enforcement. A complete enforcement control requires one of these verified architecture decisions:

- Enable Supabase native leaked-password protection on a supported plan and verify it with negative and positive Auth API tests.
- Move password creation and verification to an identity service that enforces breached-password screening on every password-setting path.
- Remove password authentication only after the platform has a verified passwordless-only configuration that rejects password-based signup, password sign-in, and password updates at the Auth API boundary. Email OTP alone is not proof that password endpoints are disabled.

Until one of these controls is active and tested, retain this client check as defence in depth and record the server-enforcement gap as open.

## Passwordless sign-in pilot

The login page now offers an optional email sign-in link for existing accounts. It calls Supabase `signInWithOtp` with `shouldCreateUser: false`, so this route does not create new customer accounts. The existing password, OAuth, and passkey routes remain available. The shared Auth callback exchanges the one-time PKCE code and applies the existing post-login MFA and membership routing.

This is an opt-in customer sign-in path, not a passwordless-only migration. It does not disable password sign-in, password signup, or password updates at the Supabase Auth API boundary. Email-link security depends on the user's email account and mailbox recovery controls. Keep platform administrators on enforced MFA/AAL2 and do not treat email possession as a substitute for their second factor.

The login response intentionally does not reveal whether an email address belongs to an account. Validate delivery, rate limiting, callback allowlists, MFA routing, invitation handling, and account recovery in an isolated Auth project before enabling a wider rollout.

## Verification

`tests/frontend/lib/passwordSecurity.test.ts` covers:

- hash-suffix parsing;
- k-anonymity prefix behavior;
- compromised-password rejection;
- fail-closed behavior when the screening service is unavailable;
- fail-closed behavior when browser Web Crypto is unavailable.

This is a compensating application control, not a claim that the Supabase dashboard's native Pro-only setting is enabled.

## Operational note

If Avenize later moves to a Supabase plan that supports native leaked-password protection, the native control can be enabled as defense in depth. The application-layer check should remain unless there is a deliberate architectural decision to remove it.