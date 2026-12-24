# Ads Gate release alignment decisions

**Decision date:** 2026-12-24  
**Repository:** River-Ways/fabric  
**Candidate branch:** release/ads-gate-candidate-20261224  
**Base:** main @ ee853666ec98fde08273db0f83dad35f6829b227

## Decisions

1. **Measurement mode: browser-only for this release.** Do not implement or enable Meta Conversions API (CAPI) in this release candidate. Reconsider only after browser proof, privacy review and a separate owner decision.
2. **Google measurement: preserve the existing GTM container as the canonical integration for now.** Do not replace it with a direct Google tag ID or operate both paths. First inventory every tag, trigger, variable, consent setting and destination in GTM-P5V9QWQX. Any removal or migration requires a documented inventory and a tested one-path transition.
3. **Consent: fail closed.** No optional analytics or advertising request before the applicable consent. Withdrawal must stop subsequent requests. Do not treat a loaded script as proof of an event or a consent state as proof of a completed conversion.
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

The candidate Cloudflare Worker policy allows only the two selected third-party script hosts: Google Tag Manager (`www.googletagmanager.com`) and Meta Pixel (`connect.facebook.net`), alongside `'self'`. It does not add a bare `https:` source, wildcard, `unsafe-inline`, `unsafe-eval`, or Cloudflare Web Analytics host to `script-src`. The existing broad HTTPS `connect-src` rule is unchanged. The Meta script remains inert until marketing consent; CSP permission is not consent and is not proof that an event fired. Network tests must prove zero requests before consent and after withdrawal.
