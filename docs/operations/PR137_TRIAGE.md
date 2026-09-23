# PR #137 Triage — `fix/feat/reconciled-constitution-ui`

Triage performed 2026-09-23. This is an inventory, not a merge. No file was
resolved mechanically.

## Corrections to the prior framing

The prior handover described #137 as having a "164-file conflict". That is not
what the repository shows:

| Measure | Value |
|---|---|
| Files changed by #137 | 164 (`17 A`, `18 D`, `124 M`, `5 R100`) |
| Commits behind `main` | 2 |
| Files changed on `main` since merge-base | 5 |
| **Files that actually conflict** | **2** (`src/pages/Landing.tsx`, `src/pages/Subscription.tsx`) |

The merge-base is `1f2a214`, so #137 is only two commits stale. The 164 is its
change size, not its conflict count. A real rebase was executed in a scratch
worktree to confirm this rather than infer it.

## Rebase result (executed, not projected)

```
git rebase origin/main     -> 2 conflicts
  src/pages/Subscription.tsx   content conflict, 1 hunk (import line)
  src/pages/Landing.tsx        modify/delete, resolved by keeping deletion
-> Successfully rebased, 11 commits replayed
```

Both conflicts were trivial:

- **`Subscription.tsx`** — both sides added an import. `main` needed
  `startPlanCheckout`; #137 needed `trackEntitlementGranted`. Both are required,
  so the resolution keeps both lines.
- **`Landing.tsx`** — #137 deletes it; `main` edited its navbar. Same
  modify/delete conflict as PR #141. Keeping the deletion is correct, because
  #141's purpose and #137's commit `89c5f7e` agree that the second homepage
  should not exist.

Rebased branch pushed for re-validation:
`reconciled-constitution-rebased` @ `88d7583`.

## Verification of the rebased result

| Check | Result |
|---|---|
| `tsc -b --force` | clean (exit 0) |
| `vitest run` | **910 passed (86 files)** — vs 847 on `main` |
| `vite build` | success, 0 errors |
| `check_ui_constitution.py` | PASS (R3 duplicates, R4 adapters, R5 dead modules) |
| `check_design_constitution.py` | PASS — hex **137** / slop 30 (baseline 1214 / 119) |

The design-constitution numbers are the significant finding. `main` currently
sits at 800 untokenized hex values; the rebased #137 holds the line at 137. The
bulk of the "legacy purge" work in this repository lives in #137, not elsewhere.

## Classification

### UNIQUE VALUE — not present on `main`, safe to keep

| Path | Kind | Note |
|---|---|---|
| `src/lib/legalDocuments.ts`, `src/lib/legalContent.ts` | add | Versioned legal corpus, 15 documents |
| `src/pages/Trust.tsx`, `src/pages/LegalDocumentPage.tsx`, `src/components/LegalPage.tsx` | add | Trust centre + document renderer |
| `src/lib/consent.ts` | add | Consent architecture |
| `src/lib/commandCenterState.ts` | add | 7-state dashboard model (evidence-derived) |
| `scripts/check_ui_constitution.py` + `ui_constitution_registry.json` | add | CI gate for one-primitive-per-purpose |
| `scripts/verify_token_cascade.py` | add | Token cascade verification |
| `.github/workflows/cloudflare-production.yml` | add | Production deploy verification |
| 5 new test files | add | consent, legal, retired routes, adapter, command-centre |
| 12 `src/components/ui/*.tsx` **deletions** | delete | Removes the duplicate Adapter/Radix primitive set |
| `src/components/EmptyStates.tsx` deletion | delete | The known duplicate-empty-state pair, finally consolidated |
| 9 migrations | mod | Fresh-database chain reproducibility |

### ALREADY SUPERSEDED BY MERGED MAIN WORK

| Path | Superseded by |
|---|---|
| `supabase/functions/subscription-management/index.ts` (context) | `c2d5210` Paystack recovery (#138) |
| `supabase/functions/paystack-reconcile/index.ts` (context) | `c2d5210` (#138) |
| `src/components/SarahChat.tsx` (context) | `300bad8` / main's later edit |

These files are touched on `main` but **not** by #137, so they do not conflict
and need no resolution. Recorded so the inventory is complete.

### OVERLAP WITH OPEN PRs — requires a decision

This is the one genuine decision in the triage.

- **#137 `89c5f7e` retires the competing homepage and deletes `Landing.tsx`** —
  exactly what **PR #141** does. These two do the same job. Only one should land;
  the other should be closed. They are not additive.
- **#137 deletes `src/pages/CookiePolicy.tsx`, `Privacy.tsx`, `Terms.tsx`** and
  replaces them with `/legal/*` documents — the surface **PR #140** edits.

  #137's replacement is materially more complete than what #140 patches:
  it includes a subprocessors table with Supabase, Cloudflare, Paddle,
  Paystack, Resend, GA4 and Sentry, plus a retention page and an AI
  transparency page.

  **#137's subprocessors list does not mention advertising tags at all**, and
  that matches production: verified live, `G-Y3Z19CEEP8` (GA4) is present in
  the served HTML, while no Meta pixel and no Google Ads tag exist in any chunk.
  So #137 does not introduce the inaccuracy #140 was raised to fix.

  Consequence: **#140 should land first** (it corrects the page that is live
  today), and #137 should land after, replacing that page with the fuller
  legal system. #140 is not wasted work; it is the correct interim state.

### CONFLICTED — resolved in the rebase

Only the two files above. Both resolutions are additive and lossless.

### REQUIRES OWNER DECISION

1. **#141 vs #137 `89c5f7e`** — duplicate remedies for the `/v1` homepage.
   #141 is the narrow one (2 files). #137 subsumes it. Landing #141 first is
   lower risk; #137 then rebases over a homepage that is already retired.
2. **`governance/PRODUCTION_GAP_REPORT.json`** — asserts a gap report; must be
   reconciled against the 44/44 PRODUCTION READY verification before it is
   treated as current.
3. **`AGENTS.md`** — #137 appends session notes. Harmless, but confirm no
   conflicting narrative is appended twice.

### SAFE TO REBASE

Yes — demonstrated, not assumed. The rebase is clean with two trivial
resolutions.

## Recommended disposition

```
PR #137 UNIQUE VALUE:
  Legal system (15 versioned documents + subprocessors + retention + AI
  transparency), consent architecture, evidence-derived dashboard state machine,
  UI-constitution CI gate + registry, token-cascade verifier, duplicate-primitive
  purge (12 ui/* deletions + EmptyStates consolidation), 5 new test files,
  fresh-database migration reproducibility.

SUPERSEDED WORK:
  Nothing inside #137's own diff is superseded. The subscription-management and
  paystack-reconcile functions live on main, not in #137, so there is nothing to
  drop there.

CONFLICTED WORK:
  2 files, both trivial and both resolved losslessly:
  Subscription.tsx (union of two needed imports), Landing.tsx (keep deletion).

SAFE TO REBASE:
  YES. Executed: 11 commits replayed; tsc clean; 910/910 tests; build clean;
  both constitution gates PASS.

OWNER DECISIONS:
  1. #141 and #137 89c5f7e are duplicate remedies — land one, close the other.
     Prefer #141 first (narrow), then #137 rebases over it.
  2. Land #140 before #137, since #140 fixes the page currently live.
  3. Reconcile governance/PRODUCTION_GAP_REPORT.json against 44/44.

RECOMMENDED DISPOSITION:
  Do not merge #137 blindly and do not resolve 164 files. Merge #140, then #141,
  then update #137 from the verified branch `reconciled-constitution-rebased`
  (@88d7583) and merge it last. All three are blocked on runner allocation, not
  on content.
```
