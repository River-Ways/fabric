# Ads Gate release alignment decisions

**Decision date:** 2026-12-24  
**Repository:** River-Ways/fabric  
**Candidate branch:** release/ads-gate-candidate-20261224  
**Base:** main @ ee853666ec98fde08273db0f83dad35f6829b227

## Decisions

1. **Measurement mode: browser-only for this release.** Do not implement or enable Meta Conversions API (CAPI) in this release candidate. Reconsider only after browser proof, privacy review and a separate owner decision.
2. **Google measurement: use the direct G-Y3Z19CEEP8 Google tag through the first-party `/metrics/` gateway. Do not load GTM-P5V9QWQX.** The published container was inspected: it configures a second GA4 destination (`G-2P8RL1T60E`), auto events/conversion marking, and automatic email, phone and address collection (`autoEmail`, `autoPhone`, `autoAddress`, and `autoPii` enabled); only an email-redaction tag is visible. This conflicts with the app's G-Y3Z19CEEP8 bootstrap and introduces unnecessary PII collection. The candidate therefore disables GTM entirely and uses one direct Google measurement destination. The gateway must not forward cookies, authorization, client IP, or precise geolocation.
3. **Consent: fail closed.** The direct Google tag loads only after analytics consent; Google ad_storage, ad_user_data and ad_personalization remain denied in this release. Meta Pixel loads only after marketing consent. No optional analytics or advertising request before the applicable consent. Withdrawal must stop subsequent requests. Do not treat a loaded script as proof of an event or a consent state as proof of a completed conversion.
4. **Meta browser pixel:** only the browser pixel may be considered in this release; it must be consent-gated, deduplicated and validated with positive and negative controls. No raw email, phone, name, UUID or other direct identifier may be transmitted in URL parameters or event payloads. Hashed identifiers are deferred with CAPI.
5. **Brand identity:** lowercase connected wordmark `avenize`; master line **The Home of Human Progress**. Canonical colours: forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, solar gold `#D9A21B`. Do not restore “The Avenue for Business”, Electric Lime or the former blue/Obsidian palette.
6. **Commercial proof:** checkout value and currency must match the persisted provider transaction and ledger. No test event, fabricated payload or metadata-only validator can close this requirement.
7. **Release authority:** candidate-only integration and Preview validation are permitted. No production deployment, CSP activation, Cloudflare rule change, migration, live pixel activation, payment or secret change is authorized by this record.

## Candidate acceptance gates

- Brand: canonical tokens and runtime cascade agree; visual regression on desktop and mobile.
- Consent: pre-consent zero optional requests; withdrawal stops subsequent requests; negative controls detect unauthorized requests.
- Measurement: one Google path; correct event, currency and value; duplicate suppression; privacy checks across URL, body and headers.
- Commercial: real provider sandbox event plus persisted ledger, subscription and entitlement evidence.
- Customer: signup, authentication, invitation acceptance and tenant isolation.
- Security and migrations: full applicable CI/security checks; migration compatibility/recovery review before any production migration.
- Release: exact-SHA independent validation and owner production authorization.

## Disposition

- Include only changes whose purpose is directly required by these gates and whose source, tests and exact-SHA evidence are reviewable.
- Hold any change with unresolved migration replay, provider evidence, GTM inventory, consent proof or broad unrelated scope.
- Exclude obsolete branding, duplicate measurement paths, speculative CAPI work and unrelated factory features.


## Preview environment contract

The Cloudflare PR Preview workflow must use the GitHub `staging` environment, never the `Production` environment. Configure these environment secrets in `staging`:

- `VITE_SUPABASE_URL`: URL of the dedicated staging Supabase project.
- `VITE_SUPABASE_ANON_KEY`: publishable/anon key for that same staging project only.
- `CLOUDFLARE_ACCOUNT_ID`: the account that owns the isolated preview Workers.
- `CLOUDFLARE_API_TOKEN`: least-privilege token limited to the preview Workers deployment/cleanup needed by this workflow.

Do not put service-role, secret, JWT-signing, database-password or production Supabase credentials into the Vite build. If any staging secret is absent, preview must fail its preflight rather than fall back to Production or a placeholder. Preview deployment must use the dedicated `wrangler.preview.jsonc` configuration and `avenize-pr-<number>` worker name.


## Browser measurement CSP

The candidate Cloudflare Worker policy allows only `'self'` and the Meta Pixel script host (`connect.facebook.net`) in `script-src`. Google Tag Gateway is first-party at `/metrics/` and does not require `www.googletagmanager.com` in browser CSP. The policy does not add a bare `https:` source, wildcard, `unsafe-inline`, `unsafe-eval`, or Cloudflare Web Analytics host. The existing broad HTTPS `connect-src` rule is unchanged. The Meta script remains inert until marketing consent; CSP permission is not consent and is not proof that an event fired. Network tests must prove zero requests before consent and after withdrawal.


## Meta browser page-URL privacy boundary

Meta Pixel automatically collects the current page URL with browser events. Therefore consent alone is not sufficient to permit a PageView on every route.

- Static marketing PageView is suppressed when the URL has any query string or fragment, on auth/internal/token routes, or when a path segment resembles an email, phone number, UUID or opaque token.
- SPA Meta PageView and non-purchase events are limited to the approved public funnel routes (`/pricing`, `/signup`, `/upgrade`) and a small allowlist of non-sensitive query keys (`currency`, `plan`, `billing` as applicable).
- A verified Purchase may be emitted only from `/app/subscription`. Before calling Meta, the browser removes the provider reference query and URL fragment from history. If the route or URL cannot be safely scrubbed, the Meta Purchase is suppressed.
- Google gateway URL sanitization does not substitute for Meta Pixel URL controls; both paths require their own tests.

These controls are fail-closed. Suppressed PageViews may reduce Meta landing-page attribution on URLs carrying campaign parameters; campaign capture remains handled by the first-party attribution flow and Google gateway. Do not weaken this boundary to increase event volume without a separate privacy review and owner decision.


## Published GTM audit evidence

On 2026-12-24 the public `https://www.googletagmanager.com/gtm.js?id=GTM-P5V9QWQX` response was fetched and its `resource.tags` configuration inspected. It contains 18 Google tag functions, all using destination `G-2P8RL1T60E`; no non-Google vendor script was identified in the published resource. The first-party data tag enables automatic email, phone and address collection with the auto-PII flag enabled. The auto-redaction tag explicitly enables email redaction only. Conversion marking includes `close_convert_lead`, `qualify_lead`, and `purchase`. This public configuration evidence is sufficient to reject loading the container as-is; it is not proof of account ownership or a complete GTM workspace export. No GTM account settings were changed.


## Required deployment configuration — owner action

The active production workflow in this repository deploys the Cloudflare Worker, not the Vercel project. Vercel's `META_PIXEL_ID` and `VITE_META_PIXEL_ID` variables are not automatically available to the GitHub Actions Cloudflare build.

Before Preview can complete its Ads Gate checks, add a verified numeric Pixel ID as `META_PIXEL_ID` to the GitHub `staging` environment. Before a production promotion, add the verified production Pixel ID as `META_PIXEL_ID` to the GitHub `Production` environment. The workflows map that one value to both Vite's `VITE_META_PIXEL_ID` (SPA) and the Cloudflare Worker `META_PIXEL_ID` binding (static marketing pages). The deploy preflight rejects missing or malformed IDs; the Worker deploy wrapper refuses to deploy without the binding.

Use a dedicated test Pixel for staging if available. Do not paste the ID into chat. No production deploy is authorized by this configuration change.
