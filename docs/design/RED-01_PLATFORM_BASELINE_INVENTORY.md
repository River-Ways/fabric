# RED-01 — Avenize platform baseline inventory

**Status:** Implemented as a source-derived baseline; visual and runtime certification remains open  
**Programme:** Global redesign — premium enterprise sophistication × modern innovation  
**Branch:** `redesign/global-excellence-20261106`  
**Pinned redesign base:** `main` at `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0`  
**Initial foundation snapshot:** `939dac8a637d5c11885ee5da36ee88ec115bcd55`  
**Production:** unchanged; this inventory and its fixes are draft-branch work only.

## 1. Repository-derived footprint

The inventory was taken from the recursive Git tree and the application route/shell source on the redesign branch.

| Surface | Observed footprint | Interpretation |
|---|---:|---|
| React page source files | 157 | Page modules, including public, authenticated, admin, portal, and supporting views |
| React component source files | 96 | Shared and feature-level components |
| CSS files under `src/styles` | 14 | Multiple historical and active styling layers |
| Route declarations in `src/App.tsx` | 181 | Includes nested routes, aliases, redirects, parameterized routes, and fallback routes; not 181 unique screens |
| Global language registry | 40 codes | Registry target is met |
| Languages marked live | 10 | `en, zh, es, hi, ar, fr, pt, yo, ha, ig` |
| Languages marked planned | 30 | Registered but not evidence of complete translated product coverage |

These counts are a structural inventory, not a quality score. They do not prove every page is linked, permission-correct, translated, responsive, or visually consistent.

## 2. Experience surfaces and ownership

### Public and acquisition
Observed route families include the canonical home, pricing, growth/resources, industry pages, comparison/answers, lead capture, contact, legal, booking, sign, and customer quote experiences. The canonical public route is `/`; `/v1` redirects to it.

### Authenticated application
The app is mounted under `/app` and wrapped by the shared `Shell`. Route-level wrappers include authentication, MFA, error boundaries, and module access checks. Existing protections must remain authoritative:
- `RequireAuth` handles membership states and session continuity.
- `MfaGate` verifies second-factor requirements.
- `RequireModule` protects module routes, not just navigation visibility.
- Route error boundaries isolate page failures.
- Existing database/RLS and server authorization remain the final security authority.

### Current primary navigation groups
The shell defines five primary groups: **Home, Reach, Money, People, Operations**, plus secondary links for reporting, governance, audit, risk, owner intelligence, and APIs. It already includes role/function-aware group ordering, accessible-module filtering, mobile navigation, workspace context, search/command access, notifications, and usage/business-pulse context.

**Design implication:** simplify labels, hierarchy, and discoverability without replacing the existing permission and role logic. Route inventory must be reconciled against navigation and command-palette destinations before routes are moved or removed.

### Executive orientation and Sarah
- `BusinessHomeExperience` is the business-home experience; `BusinessCommandCenter` is an existing command-centre component.
- `ExecutiveCockpit` is a separate executive route.
- `AskAvenize` is the canonical Sarah/assistant page. Do not reintroduce a second floating assistant surface.
- Existing AI execution, approvals, and audit contracts must be preserved; UI must distinguish suggestion, draft, approval-required, executing, completed, and failed states.

## 3. Existing shared foundations to reuse

- `src/components/AvenizeState.tsx` defines twelve states: loading, first-use, empty, refreshing, saving, success, error, partial, offline, permission, not-found, and no-results.
- `src/components/AvenizePageHeader.tsx` is the canonical responsive page identity/action header; it is now adopted by 24 business pages.
- `src/components/AvenizeSegmentedControl.tsx` is the canonical accessible view/filter selector; it is now adopted by eight modules.
- `src/styles/avenize-visual-system.css` defines typography, spacing, density, shape, motion, and icon tokens.
- `src/styles/avenize-design-constitution.css` defines the canonical Obsidian/Electric Lime identity and shared primitives.
- `src/styles/avenize-final-experience.css` normalizes shared application surfaces and mobile shell behaviour.
- `src/lib/languageRegistry.ts` contains the 40-code global language registry and rollout status.
- Existing scripts include brand, design constitution, UI contract, legacy UI, redesign closeout, localization catalog, and localization-format gates.

**Important distinction:** existence of a shared primitive or gate does not prove universal adoption or a passing result. RED-02/03 must establish and test the actual adoption contract.

## 3.1 Current redesign implementation progress

The source baseline has been extended on this branch:
- 24 core business pages now use the shared page header; eight view-heavy modules use the shared segmented control.
- Desktop navigation opens the active section by route, progressively discloses large groups, preserves the active destination, and retains all authorized destinations in the collapsed icon rail.
- App and core public pages now have keyboard skip navigation; desktop/mobile navigation landmarks are labelled.
- The canonical public homepage and product story now have explicit Obsidian/Lime system-dark surfaces.
- Representative module loading/error/first-use/no-results states have been migrated to the shared state primitive; inventory and accounting no longer present unavailable or unconfigured sources as a valid empty/zero state.
- Business Home no longer claims an all-clear when the business-health snapshot is unavailable.
- The 40-language registry remains split between 10 complete/live catalogs and 30 planned catalogs; the currency catalog has 46 codes; timezone selection now uses the browser's IANA catalog and the selected timezone is applied to shared date/time formatters.
- Static gates and browser regression cases cover these additions, but none has yet been executed successfully in this environment.

## 4. Baseline defects found and corrected in this workstream

### CSS cascade overrode the approved brand

The canonical stylesheet entrypoint imports `app-brand-overrides.css` and then `avenize-brand-final.css`. Both layers contained legacy black/gray values and the latter's app-scoped declarations overrode the newly approved Obsidian/neutral tokens. This meant the prior token/mark work could appear correct in source while the final runtime cascade still selected the retired palette.

**Correction committed on this branch:**
- `src/styles/app-brand-overrides.css`: primary, text, surface, and border values aligned to Obsidian `#171D20`, hover `#101416`, Mist `#F4F6F1`, Stone `#E7EBE2`, and current semantic neutrals.
- `src/styles/avenize-brand-final.css`: root and authenticated-surface overrides aligned to the same values; Electric Lime `#C6F36A` restored as the accent; glass and shadow neutrals aligned.
- `src/styles/avenize-homepage-excellence.css`: public visual root tokens and remaining blue/gold decorative references moved to the approved restrained Obsidian/Lime direction.

This is a source-level correction. It still requires the rendered public and authenticated surfaces to be checked in a browser at desktop, tablet, and mobile sizes.

## 5. Module inventory and redesign coverage

| Domain | Existing page families observed | Required uniform experience |
|---|---|---|
| Home / executive | Business home, dashboard, executive cockpit, owner insights, intelligence, monthly review | Prioritized business signals, explanation, source freshness, next action, drill-through |
| CRM / growth | CRM, leads, requests, quotes, sales orders/performance, properties, customer portal, campaigns, social, discovery | Customer/deal identity, pipeline stage, ownership, next activity, history, conversion |
| Projects / work | Projects, templates, tasks, operations, calendar, time, meetings, approvals | Ownership, milestones, status, dependencies, workload, timeline, decisions |
| Finance | Finance, invoices, payments, accounting, cash flow, budgets, expenses, receipts, payroll, subscription | Accurate totals, period context, reconciliation, approval, audit trail, currency clarity |
| People / HR | HR, people, recruitment, appraisals, leave, attendance, departments, organization, staff profile | Privacy-aware access, employee context, lifecycle, approvals, secure personnel data |
| Inventory / procurement | Inventory, logistics, equipment, lab/QC, maintenance, requisitions, purchase orders, vendors, procurement, assets | Stock identity, availability, movement, supplier, reorder, traceability |
| Knowledge / service | Chat, live chat, tickets, knowledge, documents, signatures, services, organizational memory | Clear ownership, response state, access scope, activity history, customer/employee confidentiality |
| Governance / platform | Governance, control/audit, risks, self-audit, data quality, monitoring, migration, platform operations, admin | Role separation, evidence, severity, remediation status, auditable actions |
| Global settings | Settings, workspace, branding, roles, security, SSO, APIs, webhooks, currency, locale | Consistent settings hierarchy, clear scope, safe confirmation, locale-aware formats |

The table groups existing page families; it is not a statement that every named workflow is complete.

## 6. Global readiness baseline

The language registry has 40 entries, but only 10 are marked `live` and 30 are marked `planned`. A registry entry is not a translated catalogue. The localization catalog gate checks completeness for languages marked live; the localization format gate checks that UI date/number formatting uses the shared formatting library. Both must be executed and their results retained before a language or global-readiness claim is made.

The locale context includes a regional locale, timezone, date/time/number preferences, and currency display. Continue by verifying end-to-end persistence, regional currency behaviour, right-to-left layout, translated text expansion, and business-specific financial settings. Do not silently convert financial amounts or treat a display currency as a ledger currency.

## 7. Required implementation sequence

1. **RED-01 — Baseline inventory:** this source-derived inventory; route and component map; known cascade and localization gaps.
2. **RED-02 — Design-system consolidation:** settle token ownership and cascade order; remove contradictory legacy overrides; define reusable page, form, table, modal, status, and navigation patterns; add regression gates.
3. **RED-03 — App shell and navigation:** simplify hierarchy and route discoverability while preserving role/module checks, MFA, workspace selection, mobile navigation, and keyboard access.
4. **RED-04 — Executive home:** make business signals, freshness, explanations, risks, and actions consistent and truthful using existing business data.
5. **RED-05 — Module rollout:** pilot CRM and then apply the same object/list/detail/form/approval/state/mobile contract across every domain in Section 5.
6. **RED-06 — Sarah:** unify assistant presentation and make context, permission, approvals, execution, and outcomes explicit.
7. **RED-07 — Public site:** unify positioning, product narrative, pricing, trust, conversion, SEO, and responsive behaviour.
8. **RED-08 — International and mobile:** validate all live catalogues, planned-language rollout, locale formatting, RTL, and native/responsive surfaces.
9. **RED-09 — Certification:** execute source gates, typecheck, lint, unit, UX/E2E, accessibility, and browser visual checks; retain exact SHA and outputs.
10. **RED-10 — Release decision:** independent review and explicit owner approval. This redesign does not authorize merge, deployment, production writes, migrations, payment verification, paid spend, or an ads-gate GO decision.

## 8. Uniform completion scorecard

Every page/module is assessed against the same weighted scorecard:

| Criterion | Weight |
|---|---:|
| Brand and design-system adherence | 10 |
| Information architecture and usability | 10 |
| Complete business workflows | 15 |
| Data correctness and integrity | 15 |
| Authorization, privacy, and tenant isolation | 15 |
| Responsive behaviour | 10 |
| Accessibility | 10 |
| Loading/empty/error/success and other relevant states | 5 |
| Performance and reliability | 5 |
| Independent verification and evidence | 5 |
| **Total** | **100** |

A module is not complete because its average score is high if it has a critical security, data-integrity, or broken-workflow defect. Critical defects are release blockers.

## 9. Verification and limitations

- Branch and PR identity were read from GitHub at the start of this pass; PR #659 remained open and draft.
- Source files were read from the redesign branch before edits; edited CSS files were written back to the same branch.
- No production endpoint, database, migration, Cloudflare configuration, deployment, payment system, or paid service was changed.
- No merge or push to `main` was performed.
- This environment did not execute the repository's npm scripts or render the app in a browser. Typecheck, lint, tests, accessibility scans, visual screenshots, and independent review remain unverified. Do not infer a pass from the code edits.

## 10. Closeout rule

The redesign is complete only when the whole route/page inventory has been reconciled, shared patterns are actually adopted across modules, real workflows and permissions are preserved, all required quality gates have recorded results, browser evidence covers representative roles and breakpoints, and an independent reviewer has examined the exact candidate SHA. The draft PR must remain unmerged until the owner authorizes the release action.
