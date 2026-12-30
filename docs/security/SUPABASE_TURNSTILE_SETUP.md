# Supabase Auth CAPTCHA with Cloudflare Turnstile

Avenize supports Cloudflare Turnstile for password sign-in, sign-up, password recovery, signup confirmation resend, and custom WebAuthn passkey challenges.

The integration is deliberately disabled by default. Do not enable the frontend flag until the matching Turnstile secret has been configured in Supabase Auth and the WebAuthn Edge Function.

## Required configuration

1. Create a Turnstile widget in Cloudflare. Restrict hostnames to the Avenize domains used by the deployment (for example, `avenize.com` and `app.avenize.com`) and the local development host only where needed.
2. Copy the **site key** into the build environment:
   - `VITE_SUPABASE_CAPTCHA_ENABLED=true`
   - `VITE_TURNSTILE_SITE_KEY=<site-key>`
3. In Supabase Dashboard, enable Auth CAPTCHA and select Cloudflare Turnstile. Configure the matching **secret key** there.
4. Configure the WebAuthn Edge Function secrets:
   - `TURNSTILE_REQUIRED=true`
   - `TURNSTILE_SECRET_KEY=<same-secret-key>`
5. Deploy the WebAuthn Edge Function after its secrets are configured.
6. Set the two `VITE_*` variables in every applicable Vercel build environment and in any other build pipeline that produces the application bundle.

Never put `TURNSTILE_SECRET_KEY` in a `VITE_*` variable or any browser-visible configuration.

## Fail-closed behavior

- When `VITE_SUPABASE_CAPTCHA_ENABLED=true`, password sign-in, sign-up, password recovery, and confirmation resend require a completed Turnstile challenge. If the site key is missing, the form remains unavailable.
- When `TURNSTILE_REQUIRED=true`, the WebAuthn authentication-challenge endpoint requires a token and verifies it server-side. Missing server secret returns a configuration error; missing, expired, or invalid tokens are rejected.
- The WebAuthn endpoint continues to apply its independent trusted-IP rate limit before performing Turnstile verification.
- OAuth buttons are paused in CAPTCHA mode because the Supabase JavaScript `signInWithOAuth` API does not expose a supported `captchaToken` field. Do not re-enable them in CAPTCHA mode without a server-enforced, verified OAuth protection path.

## Verification checklist

- [ ] Confirm the Turnstile hostname allowlist matches the exact deployed hostnames.
- [ ] Confirm Supabase Auth CAPTCHA is enabled with the Turnstile secret.
- [ ] Confirm `VITE_SUPABASE_CAPTCHA_ENABLED=true` and `VITE_TURNSTILE_SITE_KEY` are present in the target build environment.
- [ ] Confirm `TURNSTILE_REQUIRED=true` and `TURNSTILE_SECRET_KEY` are present in the WebAuthn Edge Function environment.
- [ ] Test successful and failed sign-in, sign-up, password reset, and signup resend.
- [ ] Test passkey authentication with valid, missing, expired, and invalid Turnstile tokens.
- [ ] Confirm the OAuth buttons remain unavailable while CAPTCHA mode is enabled.
- [ ] Run the production adversarial probe only after the configuration is deployed; a code change alone is not proof that the external Auth setting is active.

The repository integration does not change Supabase Dashboard settings or create Turnstile keys. Until all external configuration and runtime tests are complete, CAPTCHA remains a release-readiness blocker.
