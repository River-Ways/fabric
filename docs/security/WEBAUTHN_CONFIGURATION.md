# WebAuthn configuration

## Purpose

The passkey service must use the correct Avenize domain. It must reject requests
from origins that are not in its allowlist.

## Required settings

Set both settings for each Supabase Edge Function environment:

- `WEBAUTHN_RP_ID`: the WebAuthn relying-party domain.
- `WEBAUTHN_ORIGINS`: a comma-separated list of exact browser origins.

Production values for the Avenize app:

```text
WEBAUTHN_RP_ID=avenize.com
WEBAUTHN_ORIGINS=https://app.avenize.com
```

Use only the origins that host the passkey client. Add another origin only after
the owner approves it and the security review confirms that it is controlled by
Avenize.

For local development, use a separate local environment:

```text
WEBAUTHN_RP_ID=localhost
WEBAUTHN_ORIGINS=http://localhost:5173
```

Do not mix local origins with the production relying-party domain. Do not use
`avenize.app`, `localhost`, or another fallback as a production value.

## Validation rules

The Edge Function checks the configuration on every request:

- Both settings must exist.
- The relying-party ID must be a valid domain name.
- Every origin must be an exact origin. Do not include a path or trailing slash.
- HTTPS is required, except for localhost development.
- Each origin host must match the relying-party domain or be its subdomain.
- Localhost origins require a localhost relying-party ID.
- The service rejects browser origins that are not in the allowlist.
- The service does not return wildcard CORS access.

If the configuration is missing or invalid, the function returns HTTP 503.
Do not add a permissive fallback. Correct the environment settings instead.

## Deployment boundary

These settings are configuration, not passwords. Set them in the Supabase
Edge Function environment. Do not commit environment files or service keys.

The repository deployment plan already lists both settings as requirements for
the `webauthn` function. This document does not deploy the function or change
the live Supabase environment.

## Verification

Before enabling passkey sign-in in a deployment:

1. Confirm the production settings use `avenize.com` and
   `https://app.avenize.com`.
2. Confirm an approved origin can request passkey options.
3. Confirm an unapproved origin receives HTTP 403.
4. Confirm a missing or invalid setting returns HTTP 503.
5. Register and sign in with a test account on the exact production origin.
6. Confirm the registration and authentication ceremonies reject a wrong
   origin and a wrong relying-party ID.
7. Confirm admin accounts still complete the required MFA/AAL2 check after
   passkey sign-in. A passkey is not a reason to remove an admin MFA policy.
