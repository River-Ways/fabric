# Production Supabase Auth and Turnstile setup

Status: **application integration exists; production provider configuration is not yet verified.** Do not enable the required flag until the Cloudflare widget and Supabase secret have been configured.

**Observed configuration evidence (2026-12-26):** a read-only Cloudflare account query returned zero Turnstile widgets. The Supabase connector denied read access to project metadata/security issues for both candidate project references. Therefore no production CAPTCHA provider or leaked-password setting is verified, and no secret/configuration changes were made.

**Project-identity hold:** this runbook currently names `kgsgqvatyleetyquffya`, matching the checked-in build config, but the canonical production project has not been reconciled with the separately identified `bpxxqrrulhvvzjvndhxm` reference. Read `docs/security/PRODUCTION_SUPABASE_PROJECT_IDENTITY.md` first. Do not add the Turnstile secret, enable leaked-password protection, change Auth rate limits, or alter CAPTCHA settings in either project until the authorized owner confirms which project is the live production authority.

## Existing application integration

The repository already contains `src/components/security/TurnstileWidget.tsx`. The signup, login and password-reset screens render it and pass the returned token to Supabase Auth:
- `supabase.auth.signUp(... options.captchaToken)`
- `supabase.auth.signInWithPassword(... options.captchaToken)`
- `supabase.auth.resetPasswordForEmail(... captchaToken)`

The component reads:
- `VITE_TURNSTILE_SITE_KEY` — public widget sitekey.
- `VITE_REQUIRE_TURNSTILE=true` — fail-closed requirement flag.

The sitekey is not currently present in the tracked production environment file. `VITE_REQUIRE_TURNSTILE` is not enabled there. The code is ready, but production CAPTCHA is not active until both the client and Supabase Auth provider settings are configured.

## 1. Create the Cloudflare Turnstile widget

In the Cloudflare dashboard:
1. Open **Turnstile** and create a widget named `Avenize Production Auth`.
2. Select the Managed challenge mode.
3. Allow only the production hostnames `avenize.com` and `app.avenize.com`.
4. Add `localhost` only to a separate development widget, not the production widget.
5. Save the widget and copy both the **Sitekey** and **Secret key**.

The sitekey is public and belongs in the frontend build. The secret key must never be committed or exposed to browser/native bundles.

## 2. Enable CAPTCHA in Supabase Auth

For production project `kgsgqvatyleetyquffya`:
1. Open **Authentication → Settings → Bot and Abuse Protection**.
2. Enable **CAPTCHA protection**.
3. Select **Cloudflare Turnstile**.
4. Paste the Turnstile **Secret key**.
5. Save the settings.

Supabase Auth must verify the token server-side. Merely rendering the Turnstile widget in the browser is not sufficient.

## 3. Enable the frontend requirement

After the widget and Supabase Auth provider are configured:
- Add the public sitekey as `VITE_TURNSTILE_SITE_KEY` in `.env.production`.
- Set `VITE_REQUIRE_TURNSTILE=true` in `.env.production`.
- Rebuild and test signup, password login, passkey login and password recovery.
- Confirm a missing token and an invalid/expired token are rejected by Supabase Auth.
- Confirm a valid token succeeds on both `avenize.com` and `app.avenize.com`.

The required flag must not be enabled before the widget and Supabase secret are in place, or all password-based signup/login/recovery attempts will fail closed.

## 4. Enable leaked-password protection

Supabase's security advisor currently reports `auth_leaked_password_protection` as disabled.

In **Authentication → Settings → Password Security**, enable leaked-password protection (Have I Been Pwned / compromised-password checks) and save. Confirm the setting in the dashboard after saving.

## 5. Verify Auth rate limits and email delivery

Review **Authentication → Rate Limits** and **Authentication → SMTP Settings**:
- Supabase documents a default custom-SMTP email limit of 30 new users per hour.
- OTP sending defaults to 360 per hour, with a 60-second resend window.
- Signup confirmation and password reset have a 60-second resend window.
- Verification requests default to 360 per hour; token refresh to 1,800 per hour.

Do not increase limits blindly. Confirm the configured SMTP provider's contractual sending capacity, domain authentication, bounce handling and deliverability before increasing email quotas. Keep the anti-abuse rate limits enabled.

## 6. Evidence required for launch certification

Record:
- Cloudflare Turnstile widget name and allowed hostnames.
- Sitekey presence in production build (do not record the secret key).
- Supabase CAPTCHA enabled, provider = Cloudflare Turnstile.
- Server-side invalid-token rejection and valid-token acceptance.
- Leaked-password protection enabled.
- Auth rate-limit values and SMTP provider capacity.
- Successful signup, login and recovery test IDs with personal data redacted.

Do not put the Turnstile secret in GitHub, `.env.production`, browser code, a public issue or a screenshot. Use the Supabase dashboard secret field.
