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
