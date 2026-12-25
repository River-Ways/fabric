# International Compliance Readiness Ledger — Avenize

**Assessment date:** 2026-10-10  
**Assessment type:** Repository evidence review; not a legal opinion, certification, penetration test, or live production audit.  
**Status:** OPEN — international compliance is not yet verified.  
**Baseline reviewed:** default branch `main` at `8572d7f0883e27635b053478c1cb4e57bbfeb8b9`; remediation branch `compliance/verified-claims-contact-fix`.  
**Release gate:** Issue #382 historically reported 93 syntax errors in nine files. On 2026-10-10, the current `main` copies of those nine files were fetched and did not show the reported literal-newline/import/JSX corruption patterns. Typecheck/build status remains **UNVERIFIED**: the associated workflow jobs expose no step summaries or downloadable logs, and no fresh successful typecheck result is available. Do not infer that the compiler is clean or that the release gate has passed.

## Status vocabulary

- **VERIFIED:** evidence supports the specific technical or operational claim and applicable requirement.
- **IMPLEMENTED — UNVERIFIED:** source/configuration suggests a control exists, but effectiveness or production behavior has not been proved.
- **GAP / CLAIM RISK:** code or public wording is absent, misleading, or unsupported by evidence currently available.
- **LEGAL REVIEW REQUIRED:** applicability or sufficiency depends on facts, interpretation, or counsel.
- **FOUNDER CONFIRMATION REQUIRED:** requires accurate business facts or operational decisions not inferable from source.

No item is marked legally compliant merely because code or a policy exists.

## Confirmed source-level findings

| Area | Evidence observed | Status | Required action |
|---|---|---|---|
| Privacy/security marketing claims | On `main`, `src/pages/Privacy.tsx` states “GDPR Compliant”, “Full EU compliance”, “256-bit SSL/TLS”, “AES-256”, regular audits/penetration tests, and “SOC 2 Type II certified infrastructure”. Supporting evidence was not established in this review. | GAP / CLAIM RISK | PR #433 removes unsupported specific claims pending substantiation. Do not advertise certifications or technical specifics without evidence. |
| Legal identity | `src/pages/Privacy.tsx` and `src/pages/Terms.tsx` contain “Avenize, Inc.” and/or a San Francisco street address in the reviewed source. Legal entity and address were not independently verified. | FOUNDER CONFIRMATION REQUIRED | Confirm exact legal entity, registration jurisdiction, service address and privacy contact before publishing. PR #433 removes the unverified address/suffix; this is a temporary accuracy safeguard, not a complete legal notice. |
| Contact form | `src/pages/Contact.tsx` no longer simulates success; it explicitly states that no verified message-submission service is connected. | GAP / FOUNDER CONFIRMATION REQUIRED | The page is honest but offers no working support intake. Confirm a monitored support channel, connect and test the real flow, and do not mark contact readiness closed before that evidence exists. |
| Absolute data-sharing promise | `src/pages/Privacy.tsx` contains a broad no-sale/no-transfer promise while third-party services are referenced elsewhere in the site. Actual contracts and data flows were not verified. | GAP / CLAIM RISK | PR #433 changes wording to describe sharing circumstances. Reconcile notice with real vendors, advertising/analytics configuration, contracts and any sale/share definitions applicable under law. |
| International transfers | Main-branch privacy notice asserts Standard Contractual Clauses. Actual transfer map, vendor locations, applicable SCC modules, transfer assessments and supplementary measures were not verified. | LEGAL REVIEW REQUIRED | Confirm each transfer and lawful mechanism; update notice only after evidence exists. |
| Cookie and tracking governance | `src/components/CookieConsent.tsx` implements stored preferences, a consent banner, consent-state updates, and consent-gated GTM loading. `src/pages/CookiePolicy.tsx` describes analytics/marketing technologies including GTM, Clarity and conditional Meta Pixel. Source inspection does not establish all runtime tags are blocked before consent or that every deployed container follows consent state. | IMPLEMENTED — UNVERIFIED | Test clean-browser first visit, reject-all, granular choices, withdrawal, reload persistence, all production domains, and network requests before/after consent. Inspect GTM container configuration and any direct tags/pixels. |
| Unconditional analytics bootstrap / structured-data security claim | On `main`, `index.html` directly loads `gtag.js` before the React consent component runs, and FAQ structured data asserts RLS on every table plus encryption in transit/at rest. Those claims are not established by the HTML itself. PR #433 removes the direct analytics bootstrap and removes that unsupported security FAQ claim. | GAP REMEDIATION IN PR — UNVERIFIED | Verify no analytics/pixel network request or non-essential storage before consent on the actual public and app origins; inspect GTM container configuration and confirm any remaining tags. Validate all structured-data claims against evidence. |
| Cookie policy route | `src/pages/CookiePolicy.tsx` exists on main and privacy/terms link to `/cookies`. Route and live deployment behavior were not confirmed in this review. | IMPLEMENTED — UNVERIFIED | Confirm router registration and production URL return the intended page without redirect/challenge errors. |
| Privacy rights and deletion | Public request path: `public/delete-account.html` → `/delete-account`; Supabase email magic link uses `shouldCreateUser:false`; verified sessions route through `/auth/callback?flow=delete-account`. The requester can read status and withdraw an open request. Migration `20261225170000_account_deletion_multibusiness_scope.sql` records all active memberships and sole-owner businesses. Riverways Admin now has a gated Privacy Requests queue that can move requests to `in_review` or `rejected`; it deliberately cannot mark a request completed or delete data. Interim operator procedure: `docs/privacy/ACCOUNT_DELETION_PROCESSING_RUNBOOK.md`. Automatic purge, downstream processor deletion, backup lifecycle, completion evidence/notification and assisted recovery are not yet proven. | PARTIAL IMPLEMENTATION — PROCESSING GAP | Verify the magic-link provider and redirect allowlist in a non-production environment; test with synthetic users; implement a secure completion/evidence workflow; verify downstream deletion and backups; establish a monitored assisted-deletion channel; complete legal review. |
| Terms of service | The previous draft selected California law/San Francisco County without verified contracting-entity facts. PR #433 now removes that unsupported selection and the unverified `legal@avenize.com` mailbox, and explicitly marks governing law/legal contact incomplete pending founder confirmation and counsel review. It also removes the unsupported universal 30-day retention promise and stale EU ODR link. | OPEN RELEASE BLOCKER / LEGAL REVIEW REQUIRED | Confirm the legal entity, registration jurisdiction, service address and monitored legal contact; counsel must complete governing law, venue, consumer terms, billing/cancellation/refund and retention provisions before paid subscriptions are enabled. |
| Security tests / CI | `package.json` declares security and production-verification scripts; these definitions do not prove a successful run. CI statuses for the remediation commit were returned as failures; individual failure causes are not established here. | IMPLEMENTED — UNVERIFIED | Diagnose each required check, repair relevant failures, and record actual test output. Do not bypass release gates. |
| Build/typecheck | Issue #382 reports 93 syntax errors across nine files on main. | GAP / RELEASE BLOCKER | Repair the baseline errors in a separate change, run clean install/typecheck/tests, and retain the release gate. |

## Jurisdiction register

### Nigeria
- Assess Nigeria Data Protection Act 2023 and applicable NDPC regulations/guidance, including controller/processor role, lawful basis, privacy notices, data-subject requests, security, breach response, cross-border transfers and any registration/DPO obligations triggered by Avenize's facts.
- Confirm Nigerian legal entity/contact, data locations, subprocessors, and actual customer categories.
- Status: **LEGAL REVIEW REQUIRED + FOUNDER CONFIRMATION REQUIRED**. No complete Nigeria legal assessment was evidenced.

### EU/EEA
- Assess GDPR scope and roles, lawful bases, Article 13/14 notices, processor contracts, records of processing, data-subject rights, DPIA screening, DPO/representative requirements if triggered, international transfers, breach response, retention and security.
- Assess ePrivacy/member-state cookie and direct-marketing rules against real tags and data flows.
- Inventory AI features and assess AI Act roles/use cases, prohibited-practice screening, literacy/transparency/high-risk obligations where applicable, and relevant dates/exceptions.
- Assess Cyber Resilience Act scope for the actual product/distribution model and applicable reporting and implementation dates; do not assume a cloud SaaS is automatically in or out of scope.
- Status: **LEGAL REVIEW REQUIRED**. No blanket GDPR/AI Act/CRA compliance conclusion is justified.

### United Kingdom
- Assess UK GDPR, Data Protection Act 2018, PECR, international transfers and UK consumer/e-commerce obligations as applicable.
- Status: **LEGAL REVIEW REQUIRED**.

### United States
- Map customer states and assess applicable federal laws, FTC Act, state comprehensive privacy laws, state breach-notification laws, and sector-specific regimes where relevant. Record each statute's thresholds, exemptions, effective dates, rights and response timelines rather than treating all states alike.
- Assess California privacy requirements separately where applicable, including sale/share, targeted advertising, sensitive data and service-provider/contract rules based on actual behavior.
- Status: **LEGAL REVIEW REQUIRED**. No state-by-state applicability determination is complete.

### Other markets
- Canada (federal/provincial), Australia/New Zealand, India (including phased commencement of the DPDP framework), Singapore, Brazil and other markets require separate scope and effective-date checks before targeted entry.
- Status: **NOT ASSESSED beyond initial market register**. Do not claim worldwide compliance.

## Technical verification plan (required evidence)

1. **Data map:** identify each category of personal data, purpose, legal basis owner, data subjects, retention, source, destination, storage/backup/log location, vendor/subprocessor, and transfer mechanism.
2. **Tenant authorization:** test direct API/database access across two synthetic tenants and roles; test object-ID tampering, exports, files, search, logs, reports and admin routes.
3. **Consent:** use a fresh browser profile and network inspection to prove non-essential cookies/pixels are not set and non-essential requests are not sent before required consent; verify reject, granular save, withdrawal and reload.
4. **Rights workflow:** test access/export/correction/deletion using synthetic records; verify identity checks, downstream processors, audit trail, backup exceptions and closure evidence.
5. **Security controls:** validate secrets exposure, auth/MFA/session controls, RLS policies, privileged functions, rate limiting, logging, backup restoration, vulnerability handling and incident playbooks.
6. **AI inventory:** list each feature, provider/model, inputs, outputs, data retention/training terms, user-facing disclosure, human oversight and applicable risk classification.
7. **Production:** record current deployed commit for `avenize.com` and `app.avenize.com`, response/security headers, policy routes and consent behavior. A blocked/challenged request is UNVERIFIED, not a pass.
8. **Release gates:** repair issue #382; diagnose all failed checks; run clean dependency install, typecheck, tests, security checks and build; document exact output and commit SHA.

## Founder / counsel decisions required before claiming readiness

- Confirm legal entity, registration number/jurisdiction, service address and official support/privacy mailboxes.
- Approve actual product/data inventory and list of subprocessors/vendors and processing locations.
- Confirm target customer/data-subject locations, business model, B2B/B2C scope, and first launch markets.
- Confirm actual retention periods, deletion exceptions, support response commitments, refund/cancellation practices and billing terms.
- Determine whether DPO/representative, regulatory registration, DPIA, transfer impact assessment, AI Act role classification or sector-specific duties are triggered.
- Obtain qualified counsel's review of privacy notice, cookies, terms, DPA, transfer documents and launch-market requirements.

## Closeout decision

**Not closed.** Public claims can be corrected in code, but legal compliance cannot be certified from repository inspection alone. PR #433 remains draft pending verification of contact details, policy accuracy, tests, CI, and the main-branch typecheck blocker. Keep all unknowns explicit; do not convert them to “pass” to meet a launch date.


## Additional public-contact sweep (2026-10-10)

A repository search found that unverified mailboxes remained outside the Terms/Privacy pages: `privacy@avenize.com` in Cookie Policy, `hello@avenize.com` in Help Center, and the lead-capture error fallback. The compliance branch now removes those public references too. Cookie Policy states that the official privacy channel is unverified; Help Center routes users to the honest Contact page rather than claiming a verified direct mailbox; LeadCapture no longer sends users to an unverified fallback. Source re-fetch across Terms, Privacy, Cookie Policy, Contact, Help Center and LeadCapture found no remaining `privacy@avenize.com`, `legal@avenize.com`, `hello@avenize.com`, or fake “Message Sent!” claim. This is source inspection only; a verified monitored support/privacy/legal channel and live contact workflow remain required before paid subscriptions.


The sweep also removed `support@avenize.com` from the public account-deletion page, removed the beta-access mailto CTA from `src/pages/Automations.tsx`, and removed the unverified support mailbox from `docs/ROADMAP.md`. **Outstanding contact verification:** `public/.well-known/security.txt` still declares `security@avenize.com` as a vulnerability-disclosure contact. It must be confirmed monitored or replaced with a verified security reporting route; do not leave it assumed operational.
