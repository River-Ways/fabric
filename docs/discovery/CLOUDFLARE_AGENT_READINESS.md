# Cloudflare Agent Readiness — integrated Avenize plan

**Owner:** Avenize SEO / AEO / GEO / Discovery Intelligence  
**Status:** implementation in progress; no production configuration or deployment is certified by this document.  
**Principle:** extend the existing discovery system. Do not create a second sitemap, crawler policy, content catalogue, attribution system, or public API surface.

## Existing foundation (reuse, do not duplicate)

- `public/robots.txt`: canonical crawler policy, explicit OAI-SearchBot/GPTBot/ClaudeBot/PerplexityBot/Google-Extended groups, private-route exclusions, and sitemap reference.
- `public/sitemap.xml`: canonical public URL inventory.
- `public/llms.txt` and `public/llms-full.txt`: concise and expanded Avenize entity/product truth.
- Static public marketing pages, canonical metadata, FAQ/JSON-LD, and Cloudflare Worker static-route manifest.
- `scripts/verify_discovery_contract.py`: source-level discovery and public/private boundary gate.
- `scripts/verify-cloudflare-build.mjs` and `scripts/verify-cloudflare-production.mjs`: build-artifact and live-delivery gates.
- Discovery Intelligence (SEO/AEO/GEO targets, observations, brand truths, content quality gate and referral attribution).

Cloudflare's dashboard score is a diagnostic, not a replacement source of truth. Keep repository policy authoritative and test the served production artifact separately.

## Integrated implementation

### Content Signals

Cloudflare's Agent Readiness diagnostics and AI Crawl Control inspect `robots.txt` for Content Signals. The existing repository-owned `public/robots.txt` therefore now declares the policy in each existing crawler group, preserving all current route-specific `Allow` and `Disallow` rules. The Worker serves a separate disallow-all `robots.txt` on `app.avenize.com`, so the marketing policy is never applied to the authenticated app hostname. This is an origin-managed file change, not Cloudflare Bot Preference Sync. Cloudflare documents that Bot Preference Sync prepends managed directives and its Content Signals policy to the existing `robots.txt` when the relevant bot policies are configured; it is available on all plans. It can also enable edge blocking for AI-training crawlers when Training is set to Disallow. It is not needed for the current explicit repository policy.

The Worker also emits this origin response header only for exact public marketing routes:

```http
Content-Signal: search=yes, ai-input=yes, ai-train=no
```

This expresses the current policy: permit search indexing and real-time AI-assisted answers; do not grant permission for model training. It is a preference signal, not an access-control mechanism or a guarantee that every crawler will comply.

The response header is restricted to the marketing host and the exact `STATIC_MARKETING_PAGES` route allowlist. Prefix-wide matching is deliberately prohibited: unknown `/features/*` or `/answers/*` paths must not inherit the signal. The focused test `tests/cloudflare/discovery-content-signal.test.ts` covers known public routes, unknown routes, the authenticated app host, and token-bearing paths. It is not emitted for `app.avenize.com` or routes outside the exact allowlist.

Bot Preference Sync is optional, not required for this implementation. If it is considered later, first review the Search, Agent and Training policies, understand whether edge blocking will be activated, then verify the effective served `robots.txt` still contains every repository-owned private-route exclusion and the sitemap declaration. Cloudflare documents managed directives as being prepended to an existing file, but the served result—not an assumption about dashboard behavior—must be tested. `robots.txt` and Content Signals are crawler preferences; they do not technically prevent access. Keep route authorization and Supabase RLS as the security boundary.

### Release-pipeline corrections discovered during verification

The first Cloudflare preview artifact check had a false negative: Avenize's configured Supabase anon key may use the legacy JWT format, while the verifier only recognized newer `sb_publishable_` / `sb_anon_` key strings. The shared bundle inspector now recognizes legacy keys only when the decoded payload has `iss=supabase`, `role=anon`, and a project ref; it rejects service-role JWTs and untrusted issuers. Focused tests cover both formats and negative controls. This checks public-key presence, not secret credentials.

The launch-performance workflow also called `npm run preview` without a corresponding package script; the standard `vite preview` script has been added. Its Cloudflare Preview workflow now triggers when verifier and test files change, not only when app assets change. The CI pass also exposed stale brand-gate wording, invalid Dependency Review list separators and runtime dependency advisories; the corresponding narrow fixes are included, with fresh CI evidence still pending. The preview workflow now explicitly binds both deploy and cleanup jobs to the GitHub Actions `Preview` environment so preview jobs cannot silently fall back to repository-level or Production environment credentials. Configure `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `VITE_SUPABASE_URL`, and `VITE_SUPABASE_ANON_KEY` only in that Preview environment; the Supabase values must point to an isolated non-production project, and the anon key must never be a service-role key. Do not copy Production credentials into Preview. Until those Preview environment secrets are configured, deployment must remain blocked.

### Share site and page insights

The live zone setting `site_insights_sharing` currently reports `on` and `editable=true`. No setting change was made. Cloudflare describes this as sharing domain/page metadata with participating search and AI services; it does not publish page content, override robots/WAF controls, or grant access to protected pages. It can include sampled request/response summaries, canonical page paths, page classifications and content-change fingerprints. Cloudflare filters query strings and likely personal/one-time-code URLs, but filtering is best effort. Keep the existing private-route exclusions and access controls authoritative, and do not interpret participation as guaranteed indexing, ranking, citations or traffic.

If the owner later chooses to disable sharing, use Agent Readiness → Overview → Share site and page insights. Turning it off stops future sharing but does not recall insights already shared. This is a separate account setting from Markdown for Agents and Bot Preference Sync.

### Markdown for Agents

Enable Cloudflare's **Serve Markdown to AI agents** setting for the `avenize.com` zone (Agent Readiness → Markdown for Agents) only if the existing zone plan supports it. The live zone details API confirms `avenize.com` is on **Free Website** (`price: 0`, legacy plan `free`). Cloudflare's current documentation lists Pro, Business and Enterprise plans (and SSL for SaaS) as eligible; Free is not listed. The zone API also reports `content_converter=off` and `editable=false`. Markdown for Agents is therefore not available on the current plan. Keep it deferred; do not upgrade the Cloudflare plan or incur cost without explicit approval. If eligible access is confirmed, enable the setting and verify with an HTTP request using `Accept: text/markdown` and confirm:

- a public discovery URL returns `200` and `Content-Type: text/markdown`;
- the response includes `Vary: Accept`;
- the Markdown retains accurate page content, canonical URLs and JSON-LD;
- the origin `Content-Signal` preference remains `search=yes, ai-input=yes, ai-train=no` (Cloudflare documents that Markdown for Agents preserves an origin-supplied header);
- ordinary browser requests still receive HTML;
- app/private/token-bearing paths are not made public or indexable by this feature.

Use Cloudflare's Markdown Playground and Analytics/Logs to inspect conversions, partial failures and sampled outcomes after activation. Do not claim completion based only on the dashboard toggle.

### Sitemap and crawler controls

- Validate the existing `https://avenize.com/sitemap.xml`; do not create another sitemap.
- Keep only canonical, publicly indexable URLs in the sitemap. Signup/app entry URLs and token-bearing routes must not be listed.
- Review AI Crawl Control crawler analytics and rules. Allow useful search/answer crawlers on public pages; block or rate-limit unwanted scraping using scoped controls.
- Keep `robots.txt` as crawler guidance only. Authorization, route guards and Supabase RLS remain the real privacy boundary.

## Later levels — gated by real product capability

### Level 2: service discovery

- **API Catalog:** publish only a deliberately supported, versioned public integration API. Do not catalogue internal Supabase RPCs, admin endpoints, or tenant APIs.
- **Link Headers:** add `Link` relations only where canonical documentation, API descriptions or alternate representations actually exist.
- **Auth.md:** publish authentication instructions only after the external API, OAuth/scopes, token lifecycle, revocation, rate limits and support policy are implemented and security-reviewed. Never document internal credentials or expose secrets.

### Level 3: agentic workspace

- **WebMCP / MCP tools:** expose a small, explicit set of useful Avenize actions backed by existing business workflows.
- Require authenticated identity, tenant isolation, least privilege, server-side authorization and scoped consent.
- Require human approval for financial actions, payments, destructive operations, invitations/role changes, exports and other consequential actions.
- Make every agent action attributable, auditable, idempotent where appropriate, rate-limited and revocable.
- Agents must not bypass the same application permissions, approval thresholds or RLS that govern human users.

### Commerce

Keep optional and deferred. Only implement commerce-agent discovery when the product has a verified, safe public product/plan catalogue and an explicit checkout/transaction protocol. Never allow an agent to initiate or confirm payment merely because it can read pricing.

## Ordered workstream register

| Order | Work item | State / acceptance evidence |
|---:|---|---|
| 1 | Reuse and audit robots, sitemap, llms files and public/private boundaries | Existing assets identified; source contract already runs in local CI |
| 2 | Add Content Signals to repository robots policy and origin responses | Implemented in branch; valid robots line endings; existing crawler groups retained; app host disallow-all; exact route allowlist; focused discovery tests and legacy anon-key detector tests added; exact-head CI pending |
| 3 | Share site and page insights | Already ON (`site_insights_sharing=on`, editable); metadata-only sharing; no setting change made |
| 4 | Enable Markdown for Agents for `avenize.com` | Deferred: zone verified Free Website; Markdown for Agents is not listed as Free-eligible; no paid upgrade authorized |
| 5 | Validate sitemap and crawler reachability in Cloudflare | Live production check pending; never infer from dashboard score |
| 6 | Inspect AI Crawl Control analytics and scoped bot rules | Pending; no blanket allow/block change |
| 7 | Define supported external API and threat model | Deferred until API contract is approved and stable |
| 8 | API Catalog, Link Headers and Auth.md | Deferred behind API/security prerequisites |
| 9 | WebMCP/MCP tools and authenticated agent workflow | Deferred behind tenant, authorization, audit and approval gates |
| 10 | Commerce-agent support | Optional; deferred |
| 11 | Independent validation, production verification and certification | Pending; no release claim until exact-SHA and live evidence exist |

## Release and safety gates

1. Run `python3 scripts/verify_discovery_contract.py` on the exact candidate SHA.
2. Run the repository local CI and Cloudflare build verifier; record exact commands, counts and logs.
3. Run `tests/cloudflare/discovery-content-signal.test.ts` and `tests/scripts/bundle-env.test.mjs`; prove Content-Signal is present only on exact public marketing routes and absent on unknown, app-host and token-bearing paths; verify app-host robots isolation and safe legacy anon-key detection.
4. Verify the exact production response for `robots.txt`, `sitemap.xml`, `llms.txt`, HTML and `Accept: text/markdown`.
5. Confirm the app host remains `noindex`, private responses remain authenticated/no-store, and no tenant data is exposed.
6. Deploy only through the existing controlled Cloudflare production promotion lane. This branch does not authorize or perform production deployment.
7. Distinguish IMPLEMENTED, TESTED, MERGED, DEPLOYED, PRODUCTION VERIFIED and CERTIFIED. A dashboard score or source-level check alone cannot close the workstream.

## Cloudflare references

- Agent Readiness: https://developers.cloudflare.com/agent-readiness/
- Markdown for Agents: https://developers.cloudflare.com/fundamentals/reference/markdown-for-agents/
- AI Crawl Control: https://developers.cloudflare.com/ai-crawl-control/


## Follow-up security triage — 2026-12-30

Latest exact-head run at `aba282a6ca6a3e0354eb2daa603417574192df5f` completed the corrected marketing performance test successfully. ASAL-5, CodeQL, Dependency Review, Brand Constitution, Mobile Native Build, Feature Completeness, Capability Foundation, Agent Harness, and UX Tests also passed. The Cloudflare preview artifact passed all 48 artifact checks, but Wrangler deployment stopped because the `Preview` GitHub environment supplied an empty `CLOUDFLARE_API_TOKEN`. Configure a least-privilege token and account ID in the `Preview` environment only; do not copy Production secrets.

The same run exposed a Deno remote-module integrity mismatch for `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs`: the downloaded SHA-256 was `ebce3cd5facb654623020337f867b426ba95f71596ba87acc9e6c6f4e55905ca`, while the committed lock expected `c38da5dd6da6281964435002ce204cd586634fe3bdfb24a0ee116f48cf3292e9`. The 36 Edge Function type checks passed before this test stage failed. Do not rewrite the integrity hash until the fetched artifact is independently reviewed or the dependency is migrated to a verifiable pinned source.

The browser-storage gate's six findings were traced to:
- consent preferences stored under `cookie_consent` (not authentication cookies or credentials);
- a Meta Pixel purchase-deduplication key held in tab-scoped `sessionStorage`;
- legacy OAuth profile state that had no remaining writer and was already cleared by attribution initialization;
- a pending invitation object written by `Join` but never read by the application.

The unused invitation persistence was removed from `Join`; the obsolete OAuth profile read/cleanup was removed from `Onboarding`. The storage audit was narrowed to inspect resolved storage-key names rather than incidental words such as `cookie` or a local variable named `key`; it continues to fail closed on credential-bearing key names, PII key names, unresolved dynamic storage keys, and legacy invite-state keys. These changes are implemented in the branch; the exact-head rerun is pending.

Other failures remain real and unwaived: Semgrep reported 79 blocking findings; TruffleHog reported 25 unverified candidates (zero verified); MobSF and Gitleaks failed; generated contract artifacts are stale; migration tests, dead-UI and governance checks fail; the security launch gate has unresolved controls; acquisition readiness has one failed and three blocked checks; and the chain security-invariants gate identified additional browser-storage work before the targeted fix. Treat all as separate triage queues. No broad suppressions, scanner weakening, lockfile integrity bypass, production secret use, merge, or deployment is permitted.

Current implementation commits:
- `bd6cfbd2e2b7d662ab2f6ccf7fe727189bc154aa` — remove unused pending-invite persistence.
- `0e825d7b520fed85440d453ccaffd5ec6f67191e` — remove obsolete OAuth profile persistence.
- `ab1b6e733fff89367386de2b5f575122a02cbc93` — make browser-storage audit key-aware.
- `1c905014c8bc8b844426e31d6e01ea249079a6bb` — audit only browser-storage reads/writes; allow safe legacy-key cleanup.

Status: targeted fixes implemented, exact-head verification pending. PR remains draft. Preview deployment, independent security validation, certification, merge and production release remain blocked.
