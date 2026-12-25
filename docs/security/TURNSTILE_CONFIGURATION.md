# Cloudflare Turnstile configuration for Avenize

**Status:** code implemented for custom passkey login; enforcement remains disabled until the required secrets and hostnames are configured and verified.

## Required configuration

1. Create a Cloudflare Turnstile widget for the Avenize production hostnames:
   - `app.avenize.com`
   - `avenize.com`
   - `www.avenize.com`
   - Add the exact Vercel preview hostname(s) used for controlled testing.
2. Add the public site key to Vercel:
   - `VITE_TURNSTILE_SITE_KEY` — Preview and Production.
   - `VITE_REQUIRE_TURNSTILE=true` — enable only after the server secret is installed.
3. Add the secret to Supabase Edge Function secrets, never to Git or Vercel client variables:
   - `TURNSTILE_SECRET_KEY`
   - `TURNSTILE_REQUIRED=true`
4. Configure Supabase Auth CAPTCHA to use Turnstile with the same server-side secret. This protects password sign-in, signup, OTP and recovery flows; the custom WebAuthn integration alone does not protect those native Auth endpoints.
5. Confirm the WebAuthn Edge Function environment:
   - `WEBAUTHN_RP_ID=avenize.com` in Production.
   - `WEBAUTHN_ORIGINS=https://app.avenize.com,https://avenize.com,https://www.avenize.com`.
- `AVENIZE_ALLOWED_ORIGINS` — exact comma-separated production and preview origins for Edge Function CORS; add each preview hostname explicitly, never use a wildcard.
   - For Vercel previews, use the exact preview hostname as the RP ID and allowed origin in that preview environment. Do not use a wildcard origin.

## What the code now enforces

- Passkey challenge generation consumes the existing server-side hashed Cloudflare client-IP rate limit.
- When `TURNSTILE_REQUIRED=true`, the WebAuthn Edge Function requires a token and verifies it against Cloudflare Siteverify.
- Siteverify failure, invalid hostname, invalid origin, missing token or missing secret fails closed.
- The token is not written to logs.
- The WebAuthn Edge Function restricts CORS to the configured origins and defaults the RP ID to `avenize.com`.
- Unit tests cover valid, invalid, missing, untrusted-origin and unavailable-siteverify cases.

## Acceptance evidence

Do not mark bot protection complete until all of the following are demonstrated in a non-production environment and then production:

- The widget renders on the exact allowed host.
- A valid challenge allows passkey challenge generation.
- An invalid/expired token is rejected with HTTP 403.
- Missing secret or token is rejected when enforcement is enabled.
- An untrusted origin/hostname is rejected.
- Password sign-in, signup, OTP and recovery are protected by Supabase Auth CAPTCHA configuration.
- Existing customers can still use password and passkey recovery paths.

**No production secret or Supabase Auth setting was changed by this code change.** The owner must configure the keys and project settings, then authorize a controlled verification.
