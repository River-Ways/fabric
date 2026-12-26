# Avenize Growth & Distribution Engine — implementation foundation

Status: implementation contract and verified current-state baseline. No database migration, production write, payment action, external publication, or deployment is performed by this document.

Implementation baseline: `River-Ways/fabric` branch `fix/ads-live-checkout-guard-20261225` at `1fbe5295a4e0b596939235be1a220d4231f959f6`. This is a feature candidate, not a production release. The branch was selected because it contains the integrated Growth Command Center, Organic Growth Engine, backlink ledger and current payment/checkout guard work; it must still be reconciled with the current brand constitution and SEO guide branches before release.

## 1. Existing foundations and verified gaps

Existing code found on `main`:
- `/app/growth-center` — `src/pages/GrowthCommandCenter.tsx`, owner/admin-gated, reads product analytics events, discovery overview, attribution revenue and unit economics.
- `/app/growth-engine` — `src/pages/OrganicGrowthEngine.tsx`, reads business-scoped content opportunities and discovery observations/referrals.
- `src/lib/attribution.ts` — browser capture for first/last acquisition touches and UTM/referrer/click identifiers.
- `discovery_referrals` — existing business-scoped acquisition-provenance records; the current model records traffic/source and optional produced entity, not an affiliate/referral programme.
- `attribution_revenue` — current reporting reads campaign attribution metadata from Paystack payment transaction rows.

Not found in the audited source search:
- participant/affiliate/partner enrolment and approval;
- unique referral codes with participant ownership;
- referral-click-to-new-business attribution;
- qualified conversion and reward eligibility lifecycle;
- commission/credit ledger, reversals and payout records;
- creator/reviewer outreach and backlink inventory;
- cross-channel editorial calendar and distribution workflow.

Important scope distinction:
The existing Growth Command Center is tenant/business scoped. Avenize's own corporate marketing operation must not be mixed into customer tenants or expose one customer's acquisition data to another. Platform growth data requires a separate, explicitly authorised Avenize operator scope. Customer-facing referral reporting must remain limited to the referring participant's permitted records.

The Supabase project `avenize-staging` (`dirvyyngmsmphtgvkjoh`) is ACTIVE_HEALTHY but its migration history contains only three migrations and its public schema exposes only a small, unrelated subset of the application. It is not an adequate rehearsal environment for referral integration. The production project (`kgsgqvatyleetyquffya`) has 539 public tables and the relevant payment/discovery schema; it was inspected read-only only. No schema changes have been applied.

Production payment reality observed read-only on 2026-12-25: `payment_transactions` contains 31 rows, all `failed` Paystack `subscription_checkout` records; `business_subscriptions` has zero rows. Therefore no paid referral conversion currently qualifies for a reward. A referral feature may record valid visits and registrations, but financial reward accrual and payouts must remain disabled until a real, verified successful paid subscription exists and commercial terms are approved.

Production security advisor snapshot: 1 RLS-enabled table without a policy (`security_audit_log`), 14 anonymous-executable SECURITY DEFINER functions, 322 authenticated-executable SECURITY DEFINER functions, and leaked-password protection disabled. These are pre-existing findings, not introduced by this growth work. They require separate risk triage; new growth endpoints must not expand this surface.

Payment authority verified in source review: `payment_transactions` is the canonical payment-state ledger; the Paystack webhook is signature-verified, idempotent and re-verifies provider status; `business_subscriptions` is updated by the provider path and entitlement sync follows its subscription trigger. Browser return events are not payment proof. The repository also has an evidence-based E2E/test classifier and closeout process; referral qualification must explicitly exclude rows marked as test/E2E and must use the canonical verified payment record. The live production row contents were not independently inspected in this task, and the staging project returned only a partial set of tables, so neither is used as proof of live referral readiness.

## 2. Product objective

Operate one measurable growth system:

`research → plan → create → approve → publish → distribute → earn references → capture attribution → convert → activate → subscribe → reward → learn`

Every asset and activity has an owner, audience, intent, destination, campaign, approval state, publication evidence and measurable outcome. The system must distinguish:
- reach from qualified visits;
- referral clicks from referred registrations;
- registrations from activated businesses;
- checkout attempts from verified successful payments;
- pending rewards from approved liabilities and settled payouts.

No synthetic counts, invented reviews, fabricated customers, or unverified product claims.

## 3. Operating modules

### A. Audience and keyword intelligence
- ICP/persona, geography, industry, business size, problem and buying-stage definitions.
- Keyword records: phrase, intent, audience, market, source, observed volume/difficulty (nullable until sourced), target URL, capability evidence, priority and review date.
- Prioritise transactional/commercial and industry-specific clusters; reject thin doorway pages and near-duplicate content.

### B. Editorial library and content workflow
- Content brief → draft → evidence review → brand/legal review → approval → publish → refresh/archive.
- Fields: canonical title, slug, format, pillar, audience, market, intent, keyword cluster, author, reviewer, factual sources, product claims checked, CTA, canonical URL, publication/update dates and status.
- Quality gate: originality, source evidence, accurate product claims, human approval, canonical URL and working CTA.
- Library navigation by intent, audience, industry, business problem, capability and format.
- One source asset may be repurposed into platform-specific versions; do not cross-post identical low-value text everywhere.

### C. Campaign and distribution operations
- Campaign brief, objective, audience, offer, budget (default zero), owner, schedule, landing page, UTM convention, approval and status.
- Channel records for owned social profiles, newsletters, communities, developer platforms, launch platforms, directories, publications and partner channels.
- Per-placement record: destination, content variant, published URL, link attributes, live-check date, reach/referral evidence and next action.
- Human approval before any public post, direct outreach, paid placement or commercial commitment. No spam, scraping that violates platform rules, or automated community posting.

### D. Backlink, media and creator relations
- Prospect records: domain, publication/platform, audience, geography, topic fit, editorial/contact route, reputation review, estimated traffic/source/date (nullable), link policy, price, risk notes and owner.
- Outreach stages: researched → qualified → approved → contacted → follow-up → accepted/rejected → published → link verified.
- Record actual referring page, target URL, anchor text, follow/nofollow/sponsored/ugc attribute, first-seen and last-verified dates.
- Prioritise audience fit and real referral value over third-party authority scores. No PBNs, paid link schemes, irrelevant directories or undisclosed paid endorsements.

### E. Referral and partner programmes
Programme types: customer referral, affiliate, business partner, creator/reviewer, developer advocate and community partner.
- Participants apply or are invited; approval, suspension, terms acceptance and payout profile status are explicit.
- Each approved participant may receive a unique code and share URL; codes are revocable and collision-safe.
- Capture first-touch and last-touch separately. Recommended initial attribution window: 30 days, configurable per programme; preserve the policy version used for each attribution.
- A referred account is not eligible merely for a click or signup. Qualification requires a distinct eligible business, valid attribution, completed activation criteria and a verified successful paid subscription.
- Commission/credit rules are versioned and configurable by programme, product, market, currency, term and effective dates. The illustrative 15%/20% suggestions from strategy discussion are NOT approved commercial terms and must not be hard-coded.
- Start with configurable subscription credits where economically safe. Cash commission and payout functionality remain disabled until terms, tax/KYC, refund/chargeback handling and payout operations are approved.
- Fraud controls: self-referral checks, duplicate business/account signals, referral loops, suspicious velocity, manual review, reversals and immutable audit trail.
- No reward for internal test accounts, staff-owned test businesses, refunded/charged-back transactions or unsupported payment statuses.

### F. Attribution and conversion
- Preserve source, medium, campaign, term, content, click identifiers, landing path, referrer, referral code, first/last touch and timestamps through signup and business creation.
- Link conversions to canonical business and payment transaction identifiers; do not infer revenue from browser events.
- Only server-verified successful payment ledger rows can qualify paid conversions.
- Model registration, activation, checkout, verified payment, refund/chargeback, reward accrual, reward reversal and payout as distinct events.
- Keep existing `discovery_referrals` for acquisition provenance; do not overload it as the financial commission ledger.

### G. Reporting and learning
- Platform-level dashboard: content production, distribution, earned media, verified backlinks, qualified referral visits, signups, activated businesses, verified paid conversions, CAC where costs are recorded, net attributed receipts, reward liability and retention.
- Customer-level dashboard: only that participant's referral links, clicks/conversions as permitted, eligible rewards and statements.
- Show empty/unknown where no evidence exists; show source and date for imported third-party metrics.
- Campaign cohorts and source-level conversion; avoid double-counting across first-touch, last-touch and partner attribution.

## 4. Proposed data model (not yet migrated)

Candidate entities, subject to schema review against the complete current database:
- `growth_programmes` — programme definition, type, policy version, status and eligibility rules.
- `growth_participants` — participant identity, owner scope, approval and terms acceptance.
- `growth_referral_codes` — unique code, participant, destination, active/expiry/revocation.
- `growth_clicks` — privacy-minimised click event, code, campaign, landing path, timestamp and abuse signals.
- `growth_attributions` — first/last touch, referred business, participant, programme, policy version and attribution state.
- `growth_conversions` — canonical activation/payment/refund events linked to source records.
- `growth_reward_ledger` — append-only accrual, approval, reversal and adjustment entries; no mutable balance as source of truth.
- `growth_payouts` — approved payout batch, currency, amount, status, provider reference and reconciliation evidence.
- `growth_campaigns` / `growth_placements` — campaign plans and channel-specific publication records.
- `growth_content_assets` — briefs, drafts, approvals, publication and refresh metadata.
- `growth_prospects` / `growth_outreach` / `growth_backlinks` — prospecting, contact history and verified earned references.
- `growth_audit_events` — immutable security-sensitive actions and approval trail.

The final schema must define explicit ownership scopes, FK relationships, uniqueness constraints, idempotency keys, indexes, retention and grants. All exposed tables require RLS. Public visitors must never be able to read participant PII, commission terms, other people's referral activity or financial ledgers. Public referral-code resolution/click capture should use a narrowly scoped server-side endpoint or RPC with strict input validation, rate limiting and minimal returned data—not broad anonymous table grants.

## 5. Commercial and governance gates

Before enabling any reward:
1. Approve written programme terms and eligible event definitions.
2. Approve reward percentages/credits, currency, cap, duration and tax treatment.
3. Confirm refund/chargeback and clawback rules.
4. Confirm payout/KYC/tax process for each supported market.
5. Confirm Paystack/provider verification is authoritative and idempotent.
6. Have finance/legal review the liability and consumer/advertising disclosures.

Before public distribution:
1. Verify destination page and product capability.
2. Approve copy, claims, disclosures and campaign tracking.
3. Check the platform's rules and contact preferences.
4. Record the published URL and independently verify it.

## 6. Acceptance criteria

The referral foundation is not complete until tests prove:
- a valid code resolves to the intended active participant without exposing private participant data;
- an invalid, expired, revoked or suspended code cannot create an eligible attribution;
- first-touch and last-touch remain distinct and obey the recorded attribution policy;
- signup and business creation preserve attribution exactly once;
- duplicate events are idempotent;
- self-referrals and duplicate/test businesses are rejected or held for review;
- a click or signup never creates a financial reward;
- only a server-verified successful eligible payment creates a pending ledger accrual;
- refund/chargeback creates a reversal and prevents/recovers payout as policy permits;
- one participant cannot read another participant's clicks, conversions, statements or payout data;
- tenant users cannot access platform-wide Avenize growth data;
- finance/operator approvals and payout state changes are auditable;
- no reward is paid while the programme or payout capability is disabled.

## 7. Safe implementation sequence

1. Finish full-schema and code audit; reconcile this design with existing migrations, payment lifecycle and role model.
2. Create the referral programme migration candidate and pgTAP RLS/abuse/idempotency tests in the repository's approved migration workflow. Keep it out of active migrations until rehearsed.
3. Implement code resolution/click capture and signup attribution on a non-production path.
4. Implement customer referral centre with no reward payout enabled.
5. Implement admin approval, append-only reward ledger and reconciliation.
6. Implement partner/affiliate/creator/developer programme workflows.
7. Integrate campaign, editorial, outreach and backlink operations.
8. Verify the complete funnel with disposable staging accounts and verified staging payment events.
9. Obtain explicit release approval before any production migration, payment/payout enablement, external publication or deployment.

## 8. Explicit non-goals for this foundation
- No production database migration or data mutation.
- No live Paystack transaction, entitlement grant, commission or payout.
- No automatic posting, unsolicited outreach or paid backlink purchase.
- No fake traffic, fabricated reviews, synthetic customer records or guaranteed SEO outcomes.
- No hard-coded commission rates from an unapproved proposal.


## 9. Current repository implementation state — 2026-12-25

Implemented in the current release candidate:
- Public searchable knowledge library at `/answers`, with 10 index entries and filters for buyer intent, audience and resource type.
- Five new buyer-intent guides covering small-business software, operating beyond WhatsApp/spreadsheets, pricing total cost, consultants/agencies and all-in-one software evaluation.
- Article and FAQ structured data, canonical URLs, social metadata, sitemap entries, `llms.txt` references and Cloudflare static-route/build checks.
- Buyer-intent keyword map and weekly campaign operating playbook.
- Brand Constitution v4 cleanup: retired brand authority files deleted, UX constitution hierarchy updated, active runtime typography/palette corrected, text-only lowercase wordmark enforced and local variable fonts bundled for static pages.
- Cloudflare production authority documentation corrected against live route evidence; Vercel marked non-authoritative for customer traffic.

Still not implemented or not independently verified:
- Dedicated platform-level Avenize editorial/distribution database and operator console. Existing Growth Center and Organic Growth Engine are tenant-scoped; no verified Avenize internal marketing workspace was found.
- Social account connection and live scheduling/publishing. Metricool and Canva are suggested connection options but are not connected or authorised to publish.
- Platform-level referral participants, referral-code registry, attribution, fraud controls, reward ledger and payout workflow. Production currently has only tenant-scoped `discovery_referrals`; do not use it as an affiliate ledger.
- No successful production subscription payment is evidenced; cash commissions and credits remain disabled.
- Public browser QA of the live Worker and signup journey remains pending. The last documented external challenge probe is from 2026-10-08; do not treat that as a current human-browser result.
- The new pages and brand changes are repository candidate content, not live until the controlled Cloudflare production workflow completes.

The static knowledge library is intentionally published through version-controlled source and the Cloudflare Worker asset bundle for now. It is not represented as a dynamic CMS.

## 10. First implemented distribution utility — 2026-12-26

Implemented on branch `feat/avenize-distribution-ops-20261226`:
- `scripts/growth-link.mjs` builds consistent campaign URLs for Avenize-owned marketing and app destinations.
- Accepts only HTTPS on `avenize.com`, `www.avenize.com` and `app.avenize.com`, using the standard HTTPS port.
- Normalizes UTM values into stable lowercase labels and requires source, medium and campaign.
- Preserves unrelated destination query parameters while replacing stale UTM fields.
- Rejects email/phone-like campaign values and sensitive destination query parameters (including authentication codes/tokens).
- Adds `npm run growth:link` and `npm run test:growth-link`.
- Adds seven Node built-in test cases covering normalization, attribution fields, app-host links, external/insecure host rejection, sensitive query parameters, PII rejection and required fields.

Verification:
- The exact utility and test logic were executed with Node's built-in test runner in an isolated local check: **7 passed, 0 failed**.
- A sample command generated a correctly normalized pricing-guide URL.
- GitHub Actions has not yet reported a run for the stacked draft PR; no CI result is claimed.
- Draft PR: https://github.com/River-Ways/fabric/pull/1121 (base: `feat/avenize-growth-referral-implementation-20261225`).
- No database, production, payment, reward, publishing, outreach or deployment action was performed.

Next gate:
- Integrate this utility into the approved campaign workflow and add a campaign/placement evidence ledger only after the platform-level Avenize operator authorization boundary and production-schema rehearsal are verified. Do not reuse tenant-scoped Growth Center data as Avenize corporate marketing data.
