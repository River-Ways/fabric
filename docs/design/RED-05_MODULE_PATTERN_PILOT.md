# RED-05 — Shared module patterns and state-handling pilot

**Status:** Shared patterns implemented and adopted in representative modules; full module certification pending  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## Shared patterns

The module pilot establishes three reusable page-level contracts:

1. `AvenizePageHeader` — canonical page identity, description, and primary-action region. Adopted by 24 business pages.
2. `AvenizeSegmentedControl` — consistent pressed-button group for module view/filter selection. Adopted by Finance, HR, Operations, Social, Campaigns, Executive Cockpit, Accounting, and Payments.
3. `AvenizeState` — common loading, first-use, empty, refreshing, saving, success, error, partial, offline, permission, not-found, and no-results vocabulary, with status/alert semantics and optional actions.

## State handling migrated in this pass

- **HR:** top-level loading state now uses the shared state component.
- **Operations:** top-level loading state now uses the shared state component.
- **Inventory:** loading and source failure now block the inventory view rather than allowing an empty-looking list; failure offers a retry. First-use and filtered no-results states are distinct, and the first-use state opens the existing product form.
- **Accounting:** ledger loading and source failure are explicit; missing accounts and an empty journal have separate first-use guidance with existing creation actions.
- **Campaigns:** campaign and contact loading/first-use states now use the shared state component and existing create/add actions.
- **Meetings:** list loading, source failure/retry, and first-use versus filtered no-results states now use the shared component.
- **Requests:** list loading now uses the shared component while preserving the richer milestone/tip empty state.
- **Executive Cockpit:** the top-level intelligence loading and error states now use the shared component.
- **CRM, Projects, Finance, Payments, and People:** existing shared state usage was preserved.

## Important data-integrity correction

Inventory previously set a loading flag and tracked a source error but still rendered its list shell while loading or after failure. It now returns a clear loading/error state before computing and presenting stock totals. This prevents an unavailable inventory source from being mistaken for an empty stock catalogue.

Accounting retains its existing rule that ledger totals are not presented as zero when the source ledger cannot be read. It also no longer presents zero financial statements before a chart of accounts has been configured.

## Static acceptance

A focused frontend component test now exercises all twelve state kinds, the live status/alert roles, the busy announcement, and the retry action. The redesign closeout gate now checks:
- all 24 page-header adopters;
- all eight segmented-control adopters;
- shared state vocabulary and implementation;
- the twelve-state component accessibility/action test;
- inventory loading/error/first-use/no-results handling;
- accounting loading/error/first-use handling;
- campaign loading and first-use handling;
- meetings loading, error and contextual empty handling;
- executive cockpit loading/error handling and requests loading handling.

## Remaining rollout

The shared patterns still need adoption and review across remaining pages and sub-workflows, including vendor/procurement details, recruitment, leave/attendance, invoices/receivables, reports, documents/knowledge, and privileged governance screens. This pilot is not a claim that all 157 page files have been visually migrated.

## Verification status

The new checks and Playwright cases are committed but have not executed. The repository's latest observed GitHub Actions jobs failed before any step ran because a runner could not be allocated. No test pass or browser certification is claimed.

## Safety

No production database, migrations, Cloudflare configuration, deployment, payment action, paid spend, merge, or ads-gate decision was performed.

## RED-05 continuation — data-truth and page-pattern expansion (2026-11-07)

The module pilot was extended beyond the original eight-module segmented-control set. Four additional business surfaces now adopt the canonical page header and correct source-failure handling:

- **Vendors:** a failed supplier query no longer becomes a false empty supplier list. Loading, retry, partial/stale data and filtered no-results are explicit.
- **Recruitment:** postings and applications track independent loading and failure states. A failed query can no longer appear as an empty hiring pipeline; first-use and filtered no-results are distinct.
- **Documents:** document and folder source failures remain visible instead of clearing the current list. Search now filters the rendered folder and document collections, not just a separate count; empty search results have their own state.
- **Leave Management:** leave types, balances, requests and manager approvals are all checked for query errors. The page fails visibly instead of converting a failed source into zero balances or an all-clear approvals state.

All four pages now use the canonical page header; the closeout registry has been expanded from 24 to 28 header adopters and adds source-level assertions for these failure and search contracts.

### Source identity

- Vendors: `a25cfe6ddf40b186006069a8b8a724c3728ba81e`
- Recruitment: `a6b415d6f94dd9ba02d3e30d337afe69cee11cfe`
- Documents: `bcda482833078693fe5eed0323abc20c30972eda`
- Leave source correctness: `a6fb8818315b635cdca02227898aa35810897003`
- Leave canonical header: `2b3b86432d33506fee6f5b43d5de672d2a0f4902`
- Expanded closeout assertions: `033277153b2203daef84db54e7129f2f3c943ec0`

### Verification boundary

These are source changes and static acceptance assertions. The next Cloudflare build must pass lint, unit tests, the redesign closeout gate and production build for the exact latest branch SHA. No role-matrix browser review, screenshot evidence, accessibility audit or independent review has yet been completed. The redesign remains draft and production remains frozen.

## RED-05 continuation — procurement and budget integrity (2026-11-07)

Two further finance/procurement surfaces now use the shared page header and fail visibly when required source data cannot be read:

- **Purchase Orders:** order, vendor and product queries are treated as one required workspace load. If any source fails, the page preserves existing state and reports the unavailable source rather than presenting no purchase orders or allowing reference-data gaps to look like a valid workspace.
- **Budgets:** budget, department and cost-centre query errors are checked explicitly. A failed source no longer becomes a zero budget or incomplete allocation summary; the page offers a retry.

The shared page-header contract is now adopted by 30 pages. The closeout gate checks these procurement/budget failure contracts in addition to the four prior module continuations.

### Additional source identity

- Purchase Orders: `cb5b4c9d2f04b4502689ee7720a3c49e451bbf3d`
- Budgets: `5ec3ba58f141f4f5f633ca62161cd7fd12865a09`
- Expanded closeout gate: `e5367848ba7b012a9d01d15ee9a1329ea3db5873`

These source changes remain pending the exact-head Cloudflare build and browser-level workflow verification. No purchase order or budget records were written to production.
## RED-05 continuation — additional business-control surfaces (2026-11-07)

The pattern rollout now covers 35 business pages. Further source-truth work was applied to the following operational modules:

- **Customer Success:** account, contact, owner and action queries are all checked; failed supporting lookups no longer leave an apparently empty customer book.
- **Knowledge:** failed space/page reads preserve the existing page tree and show a retryable error instead of clearing the workspace.
- **Support Tickets:** ticket and assignee queries are checked together; a failed read no longer appears as an empty support queue.
- **Expense Claims:** category, employee-claim and manager-approval query errors are explicitly checked; the shared header is in place.
- **Sales Orders:** added a result-returning read helper while retaining the legacy best-effort helper for other callers; the Orders page now distinguishes failed reads from a genuinely empty order book and does not display zero revenue as an all-clear.
- **Cash Flow:** missing workspace context is an error, failed reads are retryable without a hard page reload, and the shared header is in place.
- **Time Tracking:** active timer, time-entry, daily-summary and timesheet reads are all checked; failures preserve known records and block misleading zero-hour summaries.

Purchase Orders and Budgets were also included in the preceding continuation. The closeout gate now asserts the new module source contracts and the 35-page shared-header list.

### Additional source identity

- Customer Success: `c43f96f5d997caca938262b0d2fd115adfd45dee`
- Knowledge: `d7d1ebc42a9b2e81d3c657cae67551067c75640f`
- Support Tickets: `cc74644375f5bd19a409a03bc301b0fee2258c61`
- Expense Claims query checks: `64956c887472531131d09693980821e5e07ebbaa`
- Sales-order result helper: `32abd468b4a39a32e9e4dc102bdbb9674d5452d7`
- Sales Orders page: `c12ce482d43d5eec275664148499883c74db4d50`
- Cash Flow: `e14c435f06a5a012174692d31a2f2b04fbaa10db`
- Time Tracking: `39166e169ff6a53535265dcdcb4515655d7137d4`
- Final static assertions for this batch: `a536ba90c2dffdcef3b8253f494ed9f0512ee190`

These are branch-only changes. The exact latest SHA still requires a successful Cloudflare build and module-level browser testing; the broader role, device, accessibility and independent-review gates remain open.
## RED-05 continuation — financial isolation and stale-session corrections (2026-11-07)

Further source inspection found two important state/tenant edge cases and one support-conversation edge case:

- **Expense Claims tenant isolation:** both employee claims and manager approval queries now include the active `business_id`, in addition to staff/status filters. Category, claim and approval query errors are checked before rendering the page.
- **Time Tracking week/session integrity:** an empty active-session result clears any stale active timer; a successful empty week query replaces the prior week's entries with an empty list. Active timer, entry, daily summary and timesheet query failures fail visibly instead of rendering zero-hour results.
- **Support conversation detail:** ticket reply loading now has its own loading/error/first-use states. A failed reply query cannot be mistaken for a ticket with no replies.
- **Cash Flow retry:** retry calls the loader directly and missing workspace context is surfaced rather than rendering zero balances.

Latest exact branch head at this update: `d54b2d9a6ad7122df2e1aed82750cb51cf6340c1`. Cloudflare build `a3916a66-8f6a-49f2-9f53-54856cc6fbe7` is queued for that SHA. This is source/read-back evidence only until the build, UI contract and browser walkthroughs pass.
## RED-05 continuation — core finance and payroll integrity (2026-11-07)

The core finance and payroll surfaces now distinguish failed reads from genuinely empty records and avoid presenting unavailable ledgers as zero:

- **Accounting:** missing workspace context and any account/journal-entry/journal-line query failure now stop the page before figures or posting actions are shown. Existing ledger state is preserved on errors.
- **Nigeria Finance & Invoicing:** invoice and payment reads are checked together; source failure blocks the receivable/collected totals and invoice actions. The page now uses the canonical header and distinguishes first-use from filtered no-results.
- **Finance Center:** overview, banking, VAT, WHT, debtors and creditors all check their data sources, handle missing business context, preserve existing data on failure and offer retry states.
- **Payroll:** payroll-run failures block misleading run totals; staff-source failures disable new payroll runs; employee-level payroll-item failures are shown separately rather than as an empty payroll run.
- **Dependency hygiene:** `playwright-core` is now declared as a direct development dependency at the already locked version `1.63.0`, removing reliance on a transitive import.

The canonical shared page-header contract is now **36 business pages**. The closeout gate has assertions for accounting, Nigeria Finance, Finance Center and Payroll source-state behavior.

### Source identity

- Accounting: `06cb7bd63fcd2b29240aca281c390464bbd96ae3`
- Nigeria Finance: `06e902fe5933e8f2658a9c6fb37d2b58f197fc44`
- Finance Center: `f1341b2709e27a018477dda7f1193376f0a8aa1e`
- Payroll: `d06bb3c3c01cd496ca2f3abab10cef7331f1b6ff` and `a98fe35189e37f5f2f3e67f927bf2a4978458ca4`
- Finance/payroll closeout assertions: `7b53d8975695d15d90a7330d12775f46dcf3427a`
- Playwright direct dependency: `2f328fa714b0a22e9d97288eda733b258879c08e` and `e33c974d06d34752caae476a4dde75715e46a5c3`

These changes are branch-only and await the next exact-SHA Cloudflare build and authenticated finance/payroll walkthrough. No production accounting entries, payroll runs, invoices, payments or migrations were created.