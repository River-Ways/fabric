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