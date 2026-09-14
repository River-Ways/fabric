# AVENIZE DISCOVERY ARCHITECTURE (SEO / GEO / AEO / AIO)

**Version:** 1.1 (2026-09-14). Enforcement: RouteMeta + sitemap/robots + CI discovery contract.

## The public/private boundary (the foundational rule)

- **Public discovery surface:** `/`, `/pricing`, `/book`, `/knowledge`, `/alternatives/*`, `/compare/*`, `/answers/*`.
- **Account entry surfaces:** `/signup` and `/login` are navigational entry points and redirect to the application host; they are not content hubs.
- **Enforcement, three layers:** `public/robots.txt` (crawler boundary + per-AI-crawler groups), `src/components/RouteMeta.tsx` (runtime public/private robots boundary), and `scripts/verify_discovery_contract.py` (source-level sitemap/canonical/static-page contract).
- **Never exposed for discovery:** tenant data, `/app/*`, admin/operator surfaces, onboarding/join flows, token-bearing routes, API/auth internals.

## Technical SEO

- `public/sitemap.xml` lists canonical public discovery URLs only.
- Discovery comparison/answer/alternative pages are static HTML under `public/` so their titles, descriptions, canonical URLs and structured data exist without requiring SPA JavaScript execution.
- `vercel.json` keeps the SPA fallback while the discovery contract verifies that every sitemap-listed discovery URL has a corresponding static HTML page and matching canonical URL.
- Canonical origin is `https://avenize.com`; legacy `avenize.riverwayse.com` and `www.avenize.com` are redirected there by the Vercel configuration.
- Structured data must describe only verified product facts. No fabricated ratings, customer counts, benchmarks, certifications or savings claims.

## GEO / AEO / AIO

- `public/llms.txt`: concise machine-readable entity truth.
- `public/llms-full.txt`: expanded product, operating-model, security, comparison and discovery context for AI systems.
- Public answer pages target explicit questions rather than generic keyword stuffing.
- Alternative and comparison pages are transparent evaluation surfaces; they must not make unsupported superiority claims.
- AI crawler groups may access public discovery content but must not be granted access to private application routes.

## Attribution (discovery → revenue)

- `src/lib/attribution.ts`: UTM/referrer capture on Landing/Pricing/Signup; onboarding records the referral linked to the new business.
- AI engines in referrers classify as `ai-citation`.
- The acquisition chain is measured as: **discovery intent → visit → signup → activation → payment → revenue**.

## Rules

1. Marketing copy about the product must match the product.
2. New public discovery route → add to static page set, sitemap, robots allow-list, RouteMeta public set and boundary tests in the same change.
3. Every discovery page must have one canonical URL on `https://avenize.com`.
4. Never expose private tenant information for discoverability.
5. External directory profiles (AlternativeTo, G2, Capterra, GetApp, Software Advice, SaaSHub, TrustRadius, PeerSpot, SourceForge, Product Hunt, etc.) are acquisition channels, not substitutes for first-party crawlable truth.
6. No production deployment is implied by discovery CI; merge and deploy remain separate release decisions.
