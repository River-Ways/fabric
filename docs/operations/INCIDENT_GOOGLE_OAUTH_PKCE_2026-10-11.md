# Incident — Google OAuth "PKCE code verifier not found in storage" (production)

- **Priority:** P0 (sign-in + launch readiness)
- **Environment:** production — `app.avenize.com`
- **Reported error:** `PKCE code verifier not found in storage`
- **Provider:** Google OAuth via Supabase (`flowType: 'pkce'`)
- **Status:** ROOT CAUSE FIXED + MERGED (`fa1565f`); **production deploy + live
  sign-in verification BLOCKED** (owner credential/runner action). No paid spend;
  PKCE preserved; no gate weakened.

## Root cause (verified against the deployed production bundle)

`supabase-js` is configured `flowType: 'pkce'`, so the **code verifier is stored
in the localStorage of the origin that starts sign-in**. The app is served on two
hosts (`wrangler.jsonc` custom domains: `avenize.com`, `app.avenize.com`).

`getCanonicalProductionOrigin()` hardcoded the marketing host in production. The
live minified auth chunk `https://app.avenize.com/assets/supabase-BsiYVGGJ.js`
contained:

```
var n=`https://avenize.com`;function r(){return n}function i(e=`/auth/callback`){...}
```

(`import.meta.env.PROD` is statically true, so the old `if (PROD) return
'https://avenize.com'` branch constant-folded.) The client wraps
`signInWithOAuth` / `signUp` / `resend` and forces
`redirectTo = https://avenize.com/auth/callback` — while the verifier lives on
`app.avenize.com`. The OAuth round-trip therefore returns to a **different
origin** than the one holding the verifier → the exchange cannot read it →
"PKCE code verifier not found in storage". Email confirmation / recovery used the
same helper and were affected identically.

Not the worker: `cloudflare/worker.ts` `redirect()` already carries the query
(`target.search = url.search`). Verified live —
`avenize.com/auth/callback 308 → app.avenize.com/auth/callback?code=…` (query
preserved).

## Live evidence captured (no secrets)

| Probe | Result |
|---|---|
| `avenize.com/auth/callback` | `308 → https://app.avenize.com/auth/callback?code=…` (query preserved) |
| `app.avenize.com/auth/callback` | `200` (SPA served) |
| Deployed auth chunk `supabase-BsiYVGGJ.js` | `var n=\`https://avenize.com\`` → hardcoded redirect origin |
| Supabase `authorize?provider=google&redirect_to=https://app.avenize.com/auth/callback` | `302` to Google **with the app-origin `redirect_to`** → the app-origin callback is an **allowed** redirect URL |
| Google OAuth `redirect_uri` | `https://kgsgqvatyleetyquffya.supabase.co/auth/v1/callback` (Supabase callback, correct) |

Conclusion: the Supabase allow-list and Google client are already correct. The
defect is the application's hardcoded redirect origin.

## Fix (merged)

`src/lib/productionDomain.ts` — pure `resolveAuthRedirectOrigin(runtimeOrigin,
configuredSiteUrl, isProd)` returns the origin the app is **actually running on**
(same-origin round trip ⇒ the verifier is readable), then a configured site URL,
then `app.avenize.com` (prod) / `localhost` (dev). The marketing host is never
used for auth. PKCE, session validation, RLS and authorization unchanged.

- Commit / PR: `fa1565f` (PR #456, squash-merged to `main`)
- Files: `src/lib/productionDomain.ts` (fix),
  `tests/frontend/lib/authRedirectOrigin.test.ts` (7 contract tests,
  negative-tested).

## Verification

- `tsc -b --force` → 0.
- Full zero-cost local route `scripts/verify-local-ci.sh --all` → **30 PASS / 0
  FAIL** (typecheck, lint, security, schema drift, session lifecycle, edge
  functions, unit, build, DB/RLS suites, UX gate).
- Deploy-equivalence: rebuilt artifact's auth chunk resolves `location.origin`
  with an `app.avenize.com` fallback; no chunk hardcodes `avenize.com` for auth
  (the single remaining literal is SEO canonical logic, unchanged).

## Production verification — BLOCKED (exact dependency)

Production still serves the pre-fix bundle (`index-CmJ_FQDR.js`,
`supabase-BsiYVGGJ.js`) because production is promoted **only** by the manual
`Avenize Cloudflare Production` workflow (`workflow_dispatch` + typed `PROMOTE`;
Cloudflare Workers Builds auto-deploy is disabled by release policy).

- **Missing credentials:** `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`
  (absent in this environment; `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` are
  present).
- **Missing runner:** the promotion job needs an allocated GitHub runner (the
  Actions allowance is exhausted → `runner_id=0`).

**Next action (owner):** run `Avenize Cloudflare Production` from `main` with
`confirm=PROMOTE` (or provide `CLOUDFLARE_API_TOKEN` + `CLOUDFLARE_ACCOUNT_ID`),
then complete a fresh Google sign-in on `https://app.avenize.com` and confirm:
sign-in succeeds → returns to the app → refresh keeps the session → sign-out
works → a second sign-in works. Live end-to-end verification is **not**
substituted with local results.
