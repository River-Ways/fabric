# RED-04 — Executive command centre integrity and experience

**Status:** Targeted implementation committed; rendered verification pending  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## Implementation

### Executive Cockpit
- Adopted the canonical responsive page header.
- Replaced its bespoke lens button strip with the shared `AvenizeSegmentedControl`.
- Exposes the selected lens through `aria-pressed` via the shared control.

### Function-aware business home
The business home already uses a progressive command-centre hierarchy: business state, one dominant next action, a short supporting-signal list, and deeper business destinations behind a disclosure. That structure was preserved.

A data-integrity defect was corrected: when every business-health source failed to load and no actions/recommendations were returned, the home previously rendered a green check and stated that nothing needed attention. That was not justified by the available evidence.

Now:
- a missing health snapshot is labelled **data unavailable**, not healthy or clear;
- the no-action state is only presented as an all-clear when a health snapshot exists;
- when the health snapshot is unavailable, the page explains that it cannot confirm an all-clear and offers a route to review business health;
- the target-setup prompt is shown only when a health snapshot exists but has no score.

This changes no data queries, tenant scoping, business metrics, or write behavior.

## Static protection

The redesign closeout gate now asserts that the home cannot claim an all-clear when the health snapshot is unavailable.

## Not yet certified

The executive home and cockpit have not yet been run in a browser against representative owner, manager, and employee accounts. Metric source correctness, role relevance, drill-through, empty/partial/error states, and responsive screenshots remain part of the final review.

## Safety

No production data, migrations, Cloudflare configuration, deployment, payments, paid spend, merge, or ads-gate decision was changed.
