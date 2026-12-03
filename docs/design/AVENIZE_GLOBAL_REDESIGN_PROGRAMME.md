# Avenize Global Redesign Programme

**Status:** Approved for implementation  
**Direction:** Premium enterprise sophistication × modern innovation  
**Scope:** Entire Avenize experience — public website, authenticated application, all roles and modules, AI experiences, responsive/mobile surfaces, and shared design system.  
**Brand authority:** Obsidian `#171D20` + Electric Lime `#C6F36A`; Hanken Grotesk Variable; Avenize brand and UX constitutions remain authoritative.

## 1. Product ambition

Avenize should make running a business feel clearer, smarter, and more effortless. The product must be credible to founders, SMEs, finance and operations leaders, employees, administrators, and enterprise buyers across global markets.

The design should communicate confidence and capability without looking cold, over-engineered, or AI-themed. The governing experience principle remains: **make complexity invisible**.

Every important surface answers:
1. Where am I?
2. What matters now?
3. What can I do next?

## 2. Design principles

1. **One product, one identity.** Public website, onboarding, authenticated app, native/mobile surfaces, Sarah, documents, and customer-facing portals share the Avenize identity.
2. **Neutral-first, lime with intent.** Obsidian anchors structure; Electric Lime highlights focus, meaningful emphasis, and selected actions. Lime is not a blanket background or decorative confetti.
3. **Human-first language.** Explain business outcomes and next actions, not database concepts or AI hype.
4. **Business objects before dashboard decoration.** Identity, status, relationships, context, and next action stay connected.
5. **Progressive disclosure.** Make the first view understandable; reveal advanced capability when it is useful.
6. **Role-aware, permission-honest.** Each role sees relevant work, but actual server-side authorization remains authoritative.
7. **Responsive continuity.** Desktop, tablet, and mobile preserve object identity, context, state, and primary actions; mobile may use a purpose-built layout.
8. **Accessible by construction.** WCAG 2.2 AA is the target; keyboard, touch, screen-reader, contrast, and reduced-motion support are design requirements.
9. **Motion communicates.** Motion indicates direction, continuity, state, or progress; it never delays routine work.
10. **Truthful data presentation.** No invented metrics, fake activity, misleading empty states, or charts without a clear business implication.

## 3. Visual system

### Palette
- Obsidian: `#171D20`
- Electric Lime: `#C6F36A`
- Light canvas: `#F4F6F1`
- Light surface: `#FFFFFF`
- Dark canvas: `#121719`
- Dark surface: `#1B2224`
- Dark elevated surface: `#20282A`
- Semantic success, warning, danger, and information colours retain their semantic meaning and must not become brand accents.

### Typography and geometry
- Hanken Grotesk Variable is the single brand typeface.
- Use a disciplined 4px spacing foundation and existing Avenize spacing/radius tokens.
- Use hierarchy, line length, weight, and whitespace rather than oversized metrics or excessive decoration.
- Use existing shared primitives and canonical state components before creating new ones.

### Interaction
- Clear default, hover, focus-visible, pressed, disabled, loading, success, and error behavior where relevant.
- Visible focus must use current Avenize semantic tokens, never retired blue fallback values.
- Touch targets should meet the established 44px minimum where practical.
- Reduced-motion preferences must be respected.
- No dead controls, unexplained state changes, or inaccessible icon-only actions.

## 4. Experience scope

### Public website and acquisition
- Clear global positioning and differentiated value proposition.
- Product-led storytelling with real interface evidence.
- Cohesive navigation, pricing, product/module pages, comparison and resource pages.
- Trust, security, privacy, accessibility, and honest capability claims.
- Conversion flows with working signup, sign-in, contact, and pricing actions.

### Onboarding and identity
- Role- and business-aware onboarding.
- Clear organization/company context.
- Helpful first-use guidance and recoverable form states.
- No implication that selecting a role grants permissions.

### Application shell and executive home
- Predictable navigation, search, command access, workspace/company context, and notifications.
- Executive orientation: attention, explanation, business implications, and next action.
- Role-relevant home experiences without fabricating data.

### Business modules
- CRM and customer intelligence.
- Projects, tasks, and operations.
- Finance, invoicing, expenses, and accounting.
- People, HR, and payroll.
- Inventory and purchasing.
- Marketing and social publishing.
- Communication, knowledge, support, reporting, and administration.

Each module must use consistent business-object patterns, permissions, forms, tables, empty/loading/error/partial states, and mobile behavior.

### Sarah and AI experiences
- AI must feel like a capable assistant inside the business workflow, not a separate novelty.
- Show source context, scope, confidence/limitations where relevant, and proposed consequences.
- Require explicit approval for consequential or external actions.
- Distinguish suggestions, drafts, queued work, completed work, and failed work.
- Never imply an action happened unless its execution result confirms it.

### Global readiness
- Support the approved 40-language direction with translated UI, locale-aware formatting, and layout expansion.
- Currency, number, date, time, and timezone formats must follow the selected locale and business settings.
- Verify RTL behavior for supported languages.
- Do not claim a language is complete until its catalogue and critical workflows are verified.

## 5. Implementation workstreams

1. **Foundation and audit:** map token ownership, CSS import/cascade order, shared primitives, public routes, app shell, role entry points, and representative module workflows. Reconcile stale visual values without introducing a parallel system.
2. **Design-system hardening:** palette and semantic tokens, typography, spacing, focus, controls, data density, cards, tables, dialogs, navigation, and state components.
3. **Public experience:** homepage, pricing, product pages, resources, comparisons, SEO/static shells, and conversion journeys.
4. **Onboarding and shell:** signup/sign-in, role-aware first use, workspace navigation, search, command surfaces, notifications, and executive home.
5. **Module pilots and rollout:** validate a representative CRM workflow end-to-end, then apply the proven patterns to Projects, Finance, HR, Inventory, Marketing, and remaining modules.
6. **Sarah and connected workflows:** integrate AI assistance into real business objects with transparent approval and execution states.
7. **Responsive and international:** mobile/tablet layouts, locale-aware formatting, 40-language catalogue readiness, and RTL validation.
8. **Certification:** static gates, typecheck, lint, unit tests, UX/E2E, accessibility, browser screenshots at representative breakpoints, and regression checks for auth, RLS, tenant boundaries, persistence, payments, and Cloudflare build output.

## 6. Definition of done

A redesign work item is complete only when:
- The exact changed files and commit identity are recorded.
- The change follows the Avenize brand and UX constitutions.
- Existing routes, business logic, authorization, RLS, tenant boundaries, and data contracts remain intact unless separately authorized.
- All visible controls work and important states are implemented.
- Desktop, tablet, and mobile layouts are inspected in a real browser.
- Keyboard/focus, screen-reader semantics, contrast, and reduced motion are checked.
- Typecheck, lint, relevant tests, and applicable design/UX gates pass.
- Screenshots or equivalent rendered evidence support visual claims.
- Failures, blocked checks, and unverified surfaces are explicitly listed.

A static check is not browser proof. A green local build is not production proof. A merged change is not a deployment claim.

## 7. Release and security boundaries

- Work on a dedicated redesign branch, separate from release-certification branches.
- Production remains frozen during this programme unless the owner explicitly authorizes a deployment.
- No merge, production write, migration, Cloudflare configuration change, payment verification, paid spend, or deployment is implied by this approval.
- Preserve the existing Cloudflare production lane; do not introduce Vercel as a production deployment path.
- Do not weaken security, authorization, privacy, or data-integrity controls to accommodate visual changes.
- Independent review and evidence remain separate from the author’s implementation claims.

## 8. Current implementation progress — 2026-11-06

The programme is in active source implementation on `redesign/global-excellence-20261106`, draft PR #659. The structural baseline is 157 page files, 181 route declarations, 96 component files, 14 stylesheet files, five primary navigation groups, and 68 distinct static navigation destination paths.

### Completed in source on this branch
- Brand tokens and contrast-aware light/dark theme foundation, including public homepage/product surfaces.
- Canonical page header adopted by 24 core business pages.
- Canonical segmented control adopted by eight view-heavy modules.
- Progressive-disclosure shell navigation, active-route group expansion, labelled navigation landmarks, and keyboard skip navigation across the app and four core public pages.
- Shared twelve-state primitive retained and expanded across representative loading, error, first-use, and no-results workflows.
- Inventory now blocks false empty states while loading or when its source fails; Accounting does not present zero financial statements before ledger setup.
- Business Home no longer claims an all-clear without a business-health snapshot.
- Sarah uses the shared page header, explicit history loading, and semantic contrast-safe actions; execution and approval logic were not changed.
- Global preference foundation: 40 language codes (10 complete/live, 30 planned), 46 currency codes, browser locale/time-zone defaults, editable workspace time zone, and timezone-aware shared date/time formatters.

### Evidence status
Static closeout gates, locale/unit tests, and Playwright regression cases have been added. They have not yet executed successfully. The latest observed GitHub Actions jobs failed before running steps because a runner could not be allocated. No browser screenshots, WCAG audit, full route/role matrix, or independent review has been completed.

### Work still open
- Migrate and review the remaining page files and subviews against the shared patterns.
- Capture desktop/tablet/mobile screenshots across representative and high-risk routes.
- Complete role and tenant-boundary checks for all affected pages.
- Verify all loading, error, permission, offline, partial, first-use, and no-results states.
- Run typecheck, lint, unit, integration, UX/E2E, visual, accessibility, and performance checks using a working runner.
- Complete translation, RTL, country-specific and regulatory work; do not expose the 30 planned languages as complete.
- Obtain independent review of the exact final candidate before any merge or release decision.

This is progress, not certification. Production remains frozen, PR #659 remains draft, and the ads gate remains a separate decision.

## 9. First implementation finding

The current `main` baseline already contains substantial Avenize design governance and a single global stylesheet entrypoint. The first implementation change on the redesign branch removes retired blue fallback values from the shared focus-state refinement layer so focus treatment resolves through the active Avenize primary token in light and dark themes.

This is a bounded source change, not a claim that the entire redesign is complete. It must be followed by rendered browser verification and a broader audit of stale tokens, duplicated overrides, role-specific surfaces, and module consistency.

## 10. Continuation implementation — 2026-11-07

The source implementation continued on the existing redesign branch; no parallel redesign branch was created.

### Implemented in this continuation
- Restored the explicit Obsidian `#171D20` and Electric Lime `#C6F36A` public-home accent after the earlier calm-first refinement had overridden the approved accent with sage.
- Reintroduced restrained ambient motion to the connected-business hero: slow halo breathing, a long-duration orbit ring, and a small core float.
- Kept motion decorative and non-blocking, with explicit `prefers-reduced-motion` overrides and reduced motion on small screens.
- Applied a low-contrast branded atmosphere to the authenticated shell and translucent sidebar treatment without changing route, navigation, role, or data behavior.
- Added closeout-gate assertions for the approved public palette, purposeful motion/reduced-motion parity, and shared authenticated-shell atmosphere.

### Exact source identity
- CSS implementation commit: `7ea76109b9a8c8540832fe822c9528aaf591f01f`
- Static-gate implementation commit: `15775ea307a4c9f03318c2a7747536117921d277`
- Branch: `redesign/global-excellence-20261106`
- PR: [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

### Verification and deployment state
- GitHub Actions runs were triggered for the updated source commit. The observed CI, UX, brand, and Cloudflare PR-preview jobs failed before producing step records; their job payloads contain `steps: null` and no downloadable logs. This is not a test result and is not being represented as a code failure or a pass.
- The Cloudflare PR-preview workflow did not produce a preview deployment.
- The production Worker remains on its 2026-10-27 deployment. No production deployment was made.
- The full page/route rollout, visual browser evidence, accessibility review, role/tenant matrix, and independent review remain outstanding.

This continuation improves the actual source but does not certify the redesign. The exact candidate must still pass executable build, test, preview, browser, accessibility, security, and independent-review requirements before production deployment.

## 10. RED-09 continuation — responsive shell visual finish

The latest implementation pass corrected a cascade conflict where the app-wide surface normalizer flattened the workspace chrome and disabled backdrop filters on the desktop sidebar and mobile/desktop shell headers. The dedicated shell layer now restores restrained translucent glass surfaces, a dark-theme equivalent, a visible active-route marker in mobile navigation, explicit keyboard focus treatment, and a reduced-motion fallback. Desktop navigation, disclosure, and command controls now meet a 44px minimum target baseline; the mobile navigation retains its larger touch targets.

The closeout gate was extended to assert these contracts. Source-level readback confirmed nine targeted shell assertions (glass surfaces, active route, focus/reduced-motion, 44px targets, and gate coverage). This is not a browser or accessibility certification.

**New source commits:** 66c51dca, ad770a85, 0ec8844d, 390c91b7, 5a950a33.

**Still blocked before deployment:** executable build/typecheck/security checks, browser rendering and screenshots, accessibility and responsive inspection, and a safe Cloudflare preview/deployment artifact. The branch remains draft PR #659 and production remains unchanged.

## 11. Module rollout continuation — 2026-11-07

Source implementation has moved beyond the initial 24-page pattern pilot. The canonical page header is now adopted by 28 pages, including Vendors, Recruitment, Documents Hub and Leave Management. The closeout gate verifies those four additions and their source-failure behavior.

Four additional correctness improvements were made:
- Vendor loading errors no longer masquerade as an empty supplier catalogue.
- Recruitment postings and applications expose separate loading and failure states.
- Document search now filters the actual rendered folders and documents; source errors preserve the last known list rather than clearing it.
- Leave type, balance, request and approval queries now fail visibly instead of allowing missing data to be interpreted as zero balances or no approvals.

Exact implementation commits are recorded in `docs/design/RED-05_MODULE_PATTERN_PILOT.md`. The latest code and static-gate changes are still awaiting the next exact-SHA Cloudflare build. This does not close the remaining full-route rollout, responsive/browser review, role matrix, accessibility, performance, translation/RTL, or independent-review requirements.

## 12. Release and certification boundary

The redesign preview pipeline has produced a successful isolated `workers.dev` preview for the earlier source SHA `2eb6d6c5dfd101d148a6c9a139ec843854459d0d` at `https://redesign-global-excellence-20261106-fabric.akinsify00511.workers.dev`. That preview was built with a non-routable placeholder Supabase URL/key; it is suitable only for static/public-surface inspection, not authenticated application validation. The later Vendors, Recruitment, Documents and Leave changes have not yet been included in a successful build.

Production remains frozen. PR #659 remains draft. The ads gate remains a separate NO-GO decision until the complete release/security/acquisition evidence and independent review are satisfied.
## 13. Finance and procurement state-integrity continuation — 2026-11-07

Purchase Orders and Budgets have joined the canonical page-header rollout, bringing the enforced adoption set to 30 pages. Purchase Orders now treats purchase-order, vendor and product queries as a required workspace load; Budgets explicitly checks budget, department and cost-centre query failures. Neither page may present a failed source as an empty order book or zero allocation.

Exact source and closeout-gate commits are recorded in `docs/design/RED-05_MODULE_PATTERN_PILOT.md`. The latest exact-head build is still required. The complete remaining page/module inventory, browser role matrix, mobile/tablet visual inspection, accessibility/performance, full translation/RTL and independent review remain open.
## 14. Additional module data-truth rollout — 2026-11-07

The canonical shared page header is now enforced across 35 business pages. Source-failure and false-empty-state remediation has also expanded into Customer Success, Knowledge, Support Tickets, Expense Claims, Sales Orders, Cash Flow and Time Tracking. The modules now distinguish a successful empty result from a failed or incomplete source read; Sales Orders additionally exposes an explicit result-returning read API while preserving compatibility for existing consumers.

Exact source and static-assertion SHAs are recorded in `docs/design/RED-05_MODULE_PATTERN_PILOT.md`. The latest source changes are awaiting exact-head Cloudflare build verification. No authenticated browser role matrix, end-to-end transaction walkthrough, mobile/tablet inspection, accessibility/performance audit or independent review is claimed complete.
## 15. Tenant and temporal data integrity — 2026-11-07

Expense Claims now explicitly scopes both employee claims and manager approvals to the active business. Time Tracking clears stale timer/session data on successful empty results and blocks misleading zero-hour displays on query failures. Support Tickets separates ticket-list failures from reply-thread failures. Cash Flow retry is now recoverable without a hard browser reload. These additions are included in the 35-page header/source-state closeout inventory.

See `docs/design/RED-05_MODULE_PATTERN_PILOT.md` for exact source commits and the current verification boundary. The latest exact-SHA Cloudflare build remains pending; no production deployment or authenticated browser sign-off is claimed.
## 16. Core finance and payroll source integrity — 2026-11-07

The shared page-header adoption gate is now 36 business pages. Accounting, Nigeria Finance & Invoicing, all six Finance Center sections, and Payroll now block false-zero financial summaries when their source reads fail. Payroll separately protects the run list, active staff source and employee-level pay-line detail. The directly imported `playwright-core` package is now explicitly declared at the already locked version.

Exact source commits and verification boundaries are recorded in `docs/design/RED-05_MODULE_PATTERN_PILOT.md`. Latest changes remain unverified by the next exact-SHA build; authenticated role and finance workflow testing remains outstanding.