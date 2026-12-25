# Avenize Global Product & Growth Readiness Assessment
## Critical engineering, market, expansion and acquisition gap map — 2026-12-25

## Purpose
This document is the execution baseline for closing Avenize engineering and marketing readiness before 2026-10-01.

"Global" means more than translating the interface. A global Business Operating System must support different business structures, currencies, tax/accounting conventions, languages, payment rails, legal/privacy expectations, connectivity conditions, mobile workflows, integrations and operating models without forcing every business into a Nigeria-first model.

## Evidence baseline

Repository/current-state evidence:
- Main production serving path is Cloudflare Worker `avenize`; Cloudflare API confirms apex and app routes are attached and version 3 receives 100% of traffic. The active deployment dates to 2026-12-03; the current repository growth/SEO candidate is not yet promoted.
- Vercel `fabric` is non-authoritative for customer traffic. Some preview builds are blocked by the Hobby build-rate limit; no paid upgrade is authorized.
- Production Supabase was inspected read-only: 540 public tables, all 540 with RLS enabled and 104 with FORCE RLS. The older 512-table count in this document is superseded; do not reuse it as current evidence.
- Production payment ledger currently contains 31 Paystack subscription-checkout rows, all failed; `business_subscriptions` has zero rows. No production paid subscription has been verified, so affiliate cash rewards and payouts must remain disabled.
- The only production referral-related table found is tenant-scoped `discovery_referrals`; it is not a platform-level affiliate/commission system. No participant, referral-code, reward-ledger or payout tables were found.
- The separate staging Supabase project is incomplete (only three migrations and a small unrelated public schema) and is not a valid integration rehearsal environment for the production referral/payment schema.
- Repository closure state reports 10 exposed locales with the same 35 translation keys, but only a small fraction of application pages are actually using the locale system.
- Native mobile workflows exist, but signed production artifacts and real-device verification remain unverified.
- Multi-currency is partial/end-to-end incomplete.
- Multi-entity consolidation is implemented through the organization/subsidiary model and consolidated metrics RPC; production customer-data certification remains outstanding.
- Data residency is not implemented.
- Data retention/deletion controls are partially implemented: retention/legal-hold controls and the controlled account-deletion processor are live; recurring execution and destructive end-to-end certification remain.
- Enterprise SSO is partial/not wired; provisioning/deprovisioning is not implemented.
- Webhook dispatch is now backed by a live queued-delivery worker using pg_cron + pg_net and a Vault-authenticated Edge Function; live scheduled invocation has been verified.
- Manufacturing/BOM, POS, barcode scanning, receipt printing and offline transaction capture are not implemented.
- Task dependencies and project templates are implemented and merged; production customer-data certification remains outstanding.
- Natural-language business querying is deferred; generative intelligence is not yet the primary operating interface.
- Campaign ROI attribution is partial.
- Public marketing content/discovery data is not yet populated at a launch-quality scale: production DB currently reports 0 discovery_content rows, 0 content_opportunities rows and 1 discovery_referrals row; discovery_targets has 5 rows, including previously observed placeholder/test data. These tables are tenant-scoped and do not constitute Avenize's platform-level growth workspace.
- Launch gate still requires live payment, live auth, mobile device pass and final live production verification before paid acquisition can be certified; the live RLS attack suite is independently green, and code-side SEO/support readiness has been closed.
- Cloudflare's Worker routes are live, but public rendered-page and crawl-surface verification remains outstanding. The last documented 403 challenge probe is from 2026-10-08; browser re-test is pending available QA wallet. The production launch operations runbook is committed at `docs/operations/LAUNCH_OPERATIONS_RUNBOOK.md`.

## Global-market assessment

### 1. P0 — Trustworthy money everywhere
Status: CRITICAL GAP

Required:
- End-to-end multi-currency ledger, not merely display currency.
- FX rates, FX gain/loss, rounding and currency conversion auditability.
- Country/region-aware tax configuration: VAT/GST/sales tax/withholding and exemptions.
- Tax-inclusive/exclusive pricing modes.
- Local invoice numbering and fiscal requirements where applicable.
- Local payment methods and provider routing by market.
- Failed-payment recovery, retries, dunning and payment-method update.
- Refunds, partial refunds, credits and chargebacks represented in the ledger.
- Payout/reconciliation visibility.
- Clear distinction between Avenize subscription billing and customer invoices collected by an Avenize customer.
- Country-specific billing address and tax identity fields.
- Strong payment-provider abstraction so Avenize is not structurally dependent on one regional rail.

Why this matters: payment localization is a conversion and trust requirement. Global checkout guidance emphasizes local payment methods, local currencies, language/conventions, mobile optimization and compliance as material parts of localization. [External benchmark: Stripe payment-localization guidance, 2025.]

### 2. P0 — Global business identity / organization model
Status: CRITICAL GAP

Current architecture is still fundamentally single-business.

Required:
- One account/user can belong to multiple organizations.
- Parent company → subsidiary → branch/location hierarchy.
- Legal entity vs operating unit distinction.
- Consolidated and entity-level reporting.
- Inter-company transactions.
- Entity-specific currencies, tax identities, fiscal calendars and numbering.
- Cross-entity permissions and segregation of duties.
- Global location model with address/timezone/country.
- Entity lifecycle: active, suspended, archived, merged.
- Consolidated dashboard without leaking restricted subsidiary data.

This is foundational for international expansion and larger customers. It should be solved before adding many country-specific features.

### 3. P0 — Localization must become a platform primitive
Status: CRITICAL GAP

The 10-locale catalog is a start, not global readiness.

Required:
- Centralized translation coverage across the application, not only selected pages.
- Translation key linting/build gate.
- Pluralization and grammatical gender where required.
- Regional locale variants (e.g. language + country).
- Date/time/number/measurement conventions.
- First day of week and working-week configuration.
- Timezone per user and per business location.
- Currency formatting independent of business base currency.
- RTL layout verification.
- Localized validation/error/help content.
- Localized public SEO metadata and content architecture where justified.
- Locale-aware PDFs/emails/notifications.
- Import/export of translation catalogs.
- Missing-translation telemetry and safe fallback.
- Avoid hard-coded Nigeria-specific copy in globally shared components.

Global principle: do not choose "10 languages" as the definition of global. Build the localization system so languages can be added without engineering each screen.

### 4. P0 — Compliance, privacy and data controls
Status: PARTIAL / ACTIVE CLOSURE

Required / remaining:
- Customer data export: server-side full business export is now implemented and live. It discovers the canonical business-scoped table set, removes the former 10,000-row browser cap, records included/excluded tables in an export manifest, stores the artifact in a private bucket, and provides a time-limited download URL. Sensitive platform credential/configuration tables are explicitly excluded and surfaced in the manifest. The current server artifact ceiling is 45 MiB; larger datasets must use scoped exports until a resumable multi-part export path is added.
- Account/business deletion workflow with dependency handling.
- Retention policies by data class.
- Legal hold support where relevant.
- Processor/subprocessor inventory.
- DPA/privacy workflow.
- Consent/preference management beyond a single marketing toggle.
- Regional privacy controls.
- Data residency strategy.
- Data-processing location disclosure.
- Audit trail retention policy.
- Security incident process.
- Access/request workflow.
- Customer-visible security/trust center.
- Enterprise security questionnaire evidence.
- Formal compliance roadmap (SOC 2 / ISO 27001 or equivalent controls, depending on target market).

Do not claim certification unless independently certified.

### 5. P0 — Security for a worldwide business system
Status: HIGH RISK / PARTIAL

Already strong areas include RLS coverage, MFA/TOTP, audit logging and permission boundaries.

Still required:
- Production RLS attack suite: repository suite is present and the current launch-gate record marks it green; retain recurring live execution evidence.
- Session revocation/expiry testing.
- Auth login, signup and password-reset rate limiting is implemented through the hardened pre-auth limiter; broader public-API coverage and production credential-stuffing simulation remain.
- File upload security.
- Malware/content scanning strategy for user documents.
- Secret/key rotation process.
- Dependency/SBOM/security scanning.
- Backup restoration test, not only backup existence.
- Disaster-recovery RPO/RTO targets and evidence.
- Security headers and CSP are implemented and enforced; live production verification remains.
- Webhook replay protection across every inbound provider.
- Fraud/abuse monitoring.
- Admin/platform access audit.
- Security event alerting.
- Formal vulnerability disclosure/security contact.

### 6. P0 — Mobile + low-connectivity operating model
Status: CRITICAL GAP

A global business app cannot assume permanent fast connectivity.

Required:
- Offline-first/poor-network mode for field workflows.
- Durable local queue.
- Conflict resolution.
- Idempotent replay.
- Offline drafts for quotes, invoices, tasks, attendance, inventory and notes.
- Camera/document capture.
- Barcode/QR scanning.
- Push notifications.
- Deep links.
- Background synchronization where platform permits.
- Device/session management.
- App update/version compatibility.
- Real-device Android and iOS certification.
- Production signed artifacts.
- Store submission readiness.
- Accessibility testing on mobile.
- Performance budgets for low-end devices.

### 7. P0 — Core operating workflows must be complete, not merely modules
Status: HIGH

Avenize already contains many modules. The next growth lever is cross-module completion.

Critical end-to-end journeys:
1. Lead → opportunity → quote → acceptance → order → delivery → invoice → payment → revenue.
2. Customer → project → task → time → invoice → payment.
3. Request → approval → procurement → PO → receipt → stock → supplier payment.
4. Employee → attendance → leave → payroll → expense → approval.
5. Product → stock → reorder → procurement → receipt → sale.
6. Meeting → transcript/notes → actions → CRM → quote/task.
7. Campaign → lead → conversion → customer → revenue attribution.
8. Business owner → recommendation → action → measurable outcome.

Every journey needs:
- permissions
- audit trail
- notifications
- error/retry states
- analytics
- mobile behavior
- export
- cancellation/rollback behavior
- human-readable explanation

### 8. P1 — Industry coverage
Status: OPPORTUNITY + PRODUCT-MARKET GAP

Do not try to build every vertical before proving the horizontal core.

Horizontal core should support:
- services/professional services
- construction/field operations
- retail
- distribution
- manufacturing
- agencies
- property/real estate
- hospitality
- education
- healthcare-adjacent non-clinical operations
- nonprofit/association
- technology/startups

Vertical packs should be configuration + workflows + terminology + templates, not forks of the product.

Immediate missing depth:
- Manufacturing: BOM, work orders, production planning, yield/waste, batch/lot traceability.
- Retail: POS, barcode, receipt printing, offline sales.
- Field services/construction: offline jobs, site reports, materials, job costing, timesheets, mobile approvals.
- Professional services: utilization, retainers, recurring billing, resource planning.
- Property: leases, units, maintenance, owner/tenant accounting.
- Distribution: warehouse/bin locations, transfers, batch/serial tracking.
- Education: admissions/student lifecycle/fees where strategically targeted.

### 9. P1 — Integrations and ecosystem
Status: HIGH OPPORTUNITY

A global operating system cannot require customers to abandon every tool they already use.

Required integration strategy:
- Accounting exports/imports and major accounting platforms.
- Banks/payment reconciliation where feasible.
- Google/Microsoft calendars and identity.
- Email synchronization.
- Storage/document providers.
- Messaging channels.
- Ecommerce/POS connectors.
- Payroll providers by market.
- CRM migration/import.
- CSV/Excel migration with mapping and validation.
- Public API expansion beyond read-only coverage.
- Reliable outbound webhooks.
- OAuth app connections.
- Integration health dashboard.
- Import/export portability.

The integration gallery should become a growth asset, not a settings page.

### 10. P1 — AI-native operating layer
Status: STRATEGIC OPPORTUNITY

The world is moving from "software with AI" toward AI embedded in business workflows. OECD's 2026 SME work reports rapid adoption of off-the-shelf AI while strategic, secure operational integration remains uneven.

Avenize opportunity:
- Business questions in natural language.
- Explainable answers with source records.
- "What changed?" daily briefing.
- "What needs attention?" proactive agent.
- Meeting → decisions → tasks → CRM actions.
- Quote/invoice/document extraction.
- Automated reconciliation suggestions.
- Workflow creation from plain language.
- Industry-specific agents.
- AI-generated reports with traceable source data.
- Permission-aware AI.
- Human approval for consequential actions.
- AI action audit log.
- Model/provider abstraction.
- AI cost controls.
- Prompt-injection and untrusted-document defenses.
- Clear AI disclosure and data-use controls.

Do not make the chatbot the product. Make the business system itself AI-operable.

### 11. P1 — Marketing acquisition machine
Status: CRITICAL GAP

Technical SEO is not a marketing strategy.

Required growth system:
- ICP definition by market and business maturity.
- Market/industry landing pages.
- Problem-led pages.
- Competitor alternative pages with factual, maintained comparisons.
- Country/localized pages only where actual demand/support exists.
- Answer/knowledge content program.
- Programmatic content only where content quality is controlled.
- Search Console and analytics ownership.
- GA4 event validation.
- Meta/Google/TikTok/LinkedIn conversion validation as applicable.
- Server-side conversion/attribution where browser loss materially affects measurement.
- First-touch + last-touch + campaign + landing page attribution.
- Signup → activation → paid → retained customer funnel.
- CAC, activation rate, conversion rate, payback, retention and LTV measurement.
- Lead source quality, not just traffic volume.
- Creative/landing-page experiment framework.
- Referral program measurement.
- Lifecycle email/onboarding sequences.
- Abandoned checkout recovery.
- Customer proof/testimonial system with consent.
- Partner/channel strategy.
- Migration/import-led acquisition.
- Product-led referral loops.

Current evidence is not sufficient to claim this machine is operating: discovery content is currently empty in the live database and only one discovery referral record exists.

### 12. P1 — Sales and customer success
Status: PARTIAL

Required:
- Guided demo flow.
- Qualification.
- Lead routing.
- Sales pipeline automation.
- Proposal/contract lifecycle.
- Onboarding checklist.
- Health score.
- Renewal/expansion alerts.
- Churn-risk signals.
- Support SLA.
- Customer-visible status/incident communication.
- In-product feedback.
- Feature-request pipeline.
- Migration concierge for larger accounts.

### 13. P1 — Pricing architecture
Status: HIGH

Required:
- Country/market pricing strategy.
- Currency-aware pricing without misleading FX.
- Tax handling.
- Purchasing-power/market segmentation only where commercially justified.
- Seat vs usage vs module pricing decision.
- Enterprise/custom pricing mechanism.
- Upgrade/downgrade/proration.
- Invoice history.
- Refund/cancellation policy.
- Failed-payment recovery.
- Annual contract support.
- Multi-entity pricing.
- Partner/reseller pricing if channel strategy is adopted.

### 14. P1 — Performance and reliability
Status: HIGH

Required production SLOs:
- Public marketing page performance budget.
- App shell performance budget.
- Time-to-interactive on low-end mobile.
- Error-rate budget.
- API latency budgets.
- Edge function timeout/retry policy.
- Queue/retry visibility.
- Background job health.
- Database connection/resource monitoring.
- Storage growth monitoring.
- Deployment rollback procedure.
- Canary/controlled release strategy.

### 15. P1 — Accessibility and inclusive UX
Status: PARTIAL / NEEDS GLOBAL TESTING

Current accessibility work is positive, but global readiness requires:
- WCAG 2.2 AA target.
- Keyboard-complete workflows.
- Screen-reader testing, not only Lighthouse.
- RTL testing.
- Text expansion testing for translated UI.
- High zoom/reflow testing.
- Reduced-motion support.
- Color/contrast.
- Touch target compliance.
- Captions/transcripts for audio/video.
- Accessible PDFs and emails.

## SWOT

### Strengths
- Broad Business OS surface across CRM, work, finance, HR, inventory, procurement, support and marketing.
- Strong tenant isolation/RLS investment.
- Adaptive workspace/progressive complexity aligns with small-business adoption barriers.
- Deterministic business intelligence already exists.
- Public API/webhook foundation.
- Payments, attribution and acquisition telemetry have been considered architecturally.
- Mobile/PWA/native foundation exists.
- Localization foundation exists and can be expanded.
- Product can differentiate around connected business context rather than another isolated departmental tool.

### Weaknesses
- Too much breadth with several incomplete end-to-end workflows.
- Single-business architecture blocks the next tier of international/enterprise expansion.
- Multi-currency, tax and global accounting are not sufficiently end-to-end.
- Localization is still incomplete at application scale.
- Mobile is not yet independently certified on real devices.
- Offline field operation is missing.
- Data residency is not implemented. Retention/deletion controls are partially implemented; recurring execution and destructive end-to-end deletion certification remain.
- Enterprise identity/provisioning is incomplete.
- Marketing content/discovery infrastructure exists but is not populated/operational at scale.
- Production verification remains blocked by Cloudflare reachability and unavailable CI runners.
- Real payment success is not independently verified.
- Many capabilities are "implemented" but not yet proven in live customer conditions.

### Opportunities
- Serve digitally underserved SMEs with a simpler operating layer.
- Use AI to compress the complexity of business software.
- Win through migration from spreadsheets + fragmented tools.
- Become particularly strong in field/mobile/low-connectivity businesses.
- Localize payment + tax + workflow infrastructure for emerging markets.
- Expand through industry packs rather than rebuilding the platform.
- Build an integration ecosystem.
- Use business-data intelligence as a retention moat.
- Partner with accountants, consultants, agencies, banks, telcos and payment providers.
- Turn public knowledge/answer content into durable acquisition.

### Threats
- Established suites have deeper integrations, ecosystems and enterprise trust.
- Local software can outperform on country-specific tax/payment workflows.
- AI-native entrants can make traditional SaaS interfaces feel obsolete.
- Payment/regulatory differences create operational and legal complexity.
- Cybersecurity incidents have disproportionate impact on SMEs.
- Global cloud/payment provider outages can block customer operations.
- Localization without native-quality translations can damage trust.
- Broad product scope can create shallow experiences and slow iteration.
- Aggressive paid acquisition before activation/retention proof can destroy unit economics.

## Critical opportunity thesis

Avenize should not attempt to win the world by having the most modules.

The strongest global product thesis is:

> **One understandable operating system that turns a business's people, money, customers, work and decisions into one connected system — localized to the way that business actually operates.**

The defensible architecture is therefore:
1. Global core.
2. Regional configuration.
3. Industry packs.
4. Integrations.
5. AI operating layer.
6. Business intelligence/data moat.

## October 1 closure order

### Wave 0 — Stop-the-line blockers
1. Restore/verify authoritative production reachability.
2. Execute real production auth matrix.
3. Maintain and periodically re-run the live RLS attack suite.
4. Execute one real payment end-to-end and reconcile it.
5. Verify production deployment revision.
6. Verify monitoring/alerts.

### Wave 1 — Global foundation
7. Complete locale platform and audit all hard-coded public/user-facing strings.
8. Build timezone/country/region model.
9. Complete end-to-end multi-currency ledger.
10. Define and implement tax abstraction.
11. Implement multi-location.
12. Start multi-entity architecture.
13. Implement and certify export/deletion/retention controls.
14. Establish data-residency strategy.
15. Complete mobile real-device certification.
16. Add offline queue for the highest-value field workflows.

### Wave 2 — Revenue engine
17. Complete attribution from landing → signup → activation → checkout → verified payment → retained usage.
18. Validate every paid-channel conversion event.
19. Populate and QA SEO/discovery content.
20. Build market/industry acquisition pages.
21. Implement lifecycle email and abandoned-checkout recovery.
22. Add referral/partner attribution.
23. Define CAC/activation/retention/LTV dashboards.

### Wave 3 — Product expansion
24. Complete integration framework and highest-value integrations.
25. Complete enterprise identity/provisioning.
26. Add AI business query + explainable recommendations.
27. Add industry packs.
28. Add manufacturing/POS/offline capabilities only according to validated market demand.
29. Establish customer-success/retention system.

## Global readiness gates

Avenize should not be labelled "global" merely because it supports multiple languages.

A market is considered launchable only when:
- language is usable,
- currency is correct,
- tax/billing behavior is correct,
- payment method works,
- timezone/date/number conventions work,
- legal/privacy disclosures are appropriate,
- core workflow works,
- mobile experience works,
- support exists,
- analytics measure the funnel,
- customer data can be exported/deleted according to policy,
- and production evidence exists.

## External benchmark context

OECD's 2025 SME digitalisation research emphasizes digitalisation as a competitiveness lever and highlights AI, fintech and digital security as important areas. OECD's 2026 D4SME survey reports that SME AI adoption is increasing, while secure and strategic operational integration remains uneven. The World Bank's 2025 AI foundations report similarly identifies connectivity, compute, context/data and competency as critical foundations, especially where digital infrastructure and skills are uneven.

These benchmarks reinforce the product direction but do not replace Avenize-specific customer research.

## Execution rule

Do not close a gap because a component, page, table or migration exists.

Each capability must move through:
**Implemented → configured → deployed → live-tested → measurable → supportable.**

Only the final state counts as closed for global growth readiness.


## Stage 2 execution update — 2026-09-26

### Global business architecture
Status: **FOUNDATION IMPLEMENTED**

Implemented in production migration `20260926224005_global_business_structure_v1`:
- explicit `organizations` configuration for legal name, country, default currency, timezone, fiscal-year start and lifecycle status;
- `legal_entities` for legal/tax identity distinct from runtime business tenancy;
- `operating_units` for reporting/operational hierarchy with parent unit, legal entity and physical location links;
- additional global location metadata on `business_locations`;
- authorization-scoped operating-structure and consolidation-scope RPCs;
- RLS + forced RLS on the new structure tables;
- one legal entity and one default operating unit backfilled for each of the existing 38 businesses, preserving current runtime tenancy.

This closes the missing structural distinction between business tenant, legal entity, operating unit and physical location at the data-model foundation. Module-level consolidation calculations remain governed by each module's own ledger/RLS contracts; the consolidation scope RPC is not a permission bypass.

### Stage 2 continuation — management surface and integrity hardening
Status: **IMPLEMENTED / DATABASE VERIFIED; DEPLOYMENT CERTIFICATION PENDING**

The Organization → Global Structure surface now supports organization-membership-authorized creation of legal entities and operating units, while preserving organization-scoped RLS. Legal entities can be created at organization level instead of incorrectly forcing a duplicate mapping to the active business; organization defaults provide the country/currency/timezone context. The global tab selector was corrected so Structure, Global Structure and Governance remain distinct routes. Display keys now support multiple operating units per business.

Production verification after the Stage 2 continuation:
- 38 businesses
- 38 active legal entities
- 38 active operating units
- 0 businesses missing a legal entity
- 0 businesses missing an operating unit
- legal_entities and operating_units: RLS + FORCE RLS enabled
- structure/consolidation SECURITY DEFINER RPCs: fixed search_path, authenticated execution only
- structural cross-organization insert probes rejected by integrity triggers
- operating-unit parent links now reject cross-organization parents and self-parenting
- the operating-structure read contract now exposes parent operating-unit relationships
- the Global Structure management surface now exposes the authorization-scoped reporting/consolidation scope without crossing into Stage 3 financial consolidation
- management UI authorization now follows active organization membership role (`group_owner` / `group_admin`) instead of the weaker local staff-role check

The authoritative production host remains Cloudflare, so this stage is not marked fully certified until the source/build gate and Cloudflare live verification can execute successfully.


## Stage 3 execution update — 2026-09-27

### Global money, currency and tax foundation
Status: **FOUNDATION IMPLEMENTED / PRODUCTION VERIFIED**

Implemented and applied to production:
- currency_catalog with 46 active ISO-4217-aligned currency records and explicit minor-unit metadata; presentation remains delegated to CLDR/ECMAScript Intl.
- legal-entity and operating-unit dimensions added to the core accounting/payment records so financial reporting can distinguish legal identity and operating structure without collapsing the existing business tenant.
- effective-dated, legal-entity-scoped tax_rules migrated from the existing 38 business tax configurations; tax country, regime and registration state are now explicit on legal entities.
- canonical exchange_rates fields restored after detecting production schema drift; no fabricated market rate was inserted.
- strict FX conversion RPCs return unavailable/NULL when an effective rate is missing rather than silently using a 1:1 fallback.
- protected money/tax RPC execution is authenticated-only and search-path hardened.

Standards used for the foundation: ISO 4217 for currency identifiers/minor-unit semantics and Unicode CLDR/ECMAScript Intl for localized currency presentation. ISO 4217 remains the external reference standard for internationally recognized currency codes. CLDR explicitly treats currency presentation as locale-sensitive rather than a single global symbol rule.

Production verification: 46 active currencies; 38 tax rules across 38 legal entities; 38 businesses; 114 accounting rows with legal-entity dimensions; 0 malformed exchange-rate rows; anonymous execution denied on the new protected money/tax RPCs.

This is the global money/tax foundation, not a claim that every country's tax law or live FX provider has been configured. Country-specific tax packs, live rate providers and jurisdictional compliance evidence remain configuration/market rollout work rather than silently hard-coded into the core.

## Stage 4 execution update — 2026-09-29

### Customer data export
Status: **IMPLEMENTED / LIVE BACKEND VERIFIED**

The former browser-only export path has been closed for full business backups:
- The `export-business-data` authenticated Edge Function is deployed and active.
- The function resolves the signed-in user to the canonical business membership before reading business data.
- The export table set is discovered from the live schema through `list_exportable_business_tables()`, rather than a frontend allowlist.
- Pagination is server-side at 1,000 rows per page, removing the previous 10,000-row browser cap.
- Every export records an explicit version, scope, included tables and excluded tables.
- Sensitive platform credential/configuration tables are explicitly excluded rather than silently skipped.
- Artifacts are stored in the private `data-exports` bucket with a seven-day export record expiry and one-hour signed download URLs.
- The export UI now downloads the stored artifact instead of re-querying live tables for completed full backups.
- Any unreadable exportable table causes the full export to be marked failed and returns the failure in the manifest; no partial export is presented as complete.

Known boundary: the current server artifact is capped at 45 MiB to stay inside the deployed Edge Function/storage resource envelope. This is an explicit failure boundary, not silent truncation. Scoped exports remain available for larger datasets. A future resumable multipart export can remove this ceiling.

This closes the previous client-side allowlist + 10,000-row cap + silent-skip implementation gap, but the broader compliance gate remains open for data residency, enterprise SSO/provisioning, regional privacy controls, security evidence and destructive end-to-end deletion certification.