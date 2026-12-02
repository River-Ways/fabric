# AVENIZE DUPLICATION INVENTORY

**Purpose:** the answer to "has this already been built, and how many times?"
Read this before adding a theme, an auth path, an email path, a money helper, an
AI orchestrator, or an entitlement check.

**Verified against:** `origin/main` @ `ee85366` (2026-12-02), by direct tree
inspection. Every row cites a path and line you can open. Nothing here is
inferred from documentation.

**Method note:** this is a *duplication* inventory, not a capability inventory.
`SUBSYSTEM_INVENTORY.md` already records that Email is "COMPLETE" and Entitlements
are "COMPLETE". Both statements are true at the capability level and misleading at
the implementation level: there are two email senders and five entitlement
implementations. That distinction is the point of this document.

Severity: **P0** blocks release or can break a screen · **P1** will cause divergence
· **P2** maintenance cost only.

---

## Summary

| Concern | Implementations | Verdict | Severity |
|---|---|---|---|
| Theme / design tokens | 5 `--av-primary` declarations, 3 values | Contested cascade | **P0** |
| User appearance | 0 (business-level only) | **Missing** | **P0** (directive §4) |
| Permission matrix | 2 | Duplicated | P1 |
| Email send | 2 direct Resend callers | Duplicated | **P0** |
| Money formatting | 4 | Duplicated | P1 |
| Money arithmetic | 0 modules, inline floats | **Missing** | **P0** |
| AI orchestration | 2 paths (answer / act) | Intentional, must be documented | P2 |
| Entitlements / plans | 5 | Duplicated, one unreachable vocabulary | **P0** |
| Payment providers | 2 (Paystack, Paddle) | Dual stack, both wired | P1 |
| Business logic module | `businessOS.ts` 3,376 lines | God module | P1 |
| Auth provider | 1 | **Clean** | — |
| Supabase client | 1 | **Clean** | — |
| Event bus | 1 | **Clean** | — |
| Notifications | 1 | **Clean** | — |

---

## 1. Theme and design tokens — P0

`--av-primary` is declared five times across four files, with three values:

| File | Line | Value |
|---|---|---|
| `src/styles/avenize-brand.css` | 22 | `var(--av-brand-navy)` (navy) |
| `src/styles/avenize-design-constitution.css` | 1703 | `#155bb4` |
| `src/styles/app-brand-overrides.css` | 4 | `#111111` |
| `src/styles/avenize-brand-final.css` | 10 | `#111111` |
| `src/styles/avenize-brand-final.css` | 121 | `#111111` |

Effective load order (`src/main.tsx:7` → `src/styles/avenize.css:10-18`):

```
avenize.css
 ├── ../index.css → avenize-brand.css (navy) → design-constitution.css (#155bb4)
 ├── app-brand-overrides.css (#111111)
 ├── avenize-brand-final.css (#111111)     ← cascade winner
 ├── avenize-visual-system.css
 ├── accessibility-overrides.css
 ├── avenize-final-experience.css
 ├── avenize-homepage-excellence.css
 ├── avenize-design-refinement.css
 └── avenize-marketing-site-refinement.css
```

Static result: `#111111`. **Runtime result differs again:** `BrandingContext`
sets `--av-primary` to `rgb(6, 74, 143)` on mount (see §2). So the colour a user
actually sees is a fourth value, produced by JavaScript, and it depends on
whether a `business_branding` row exists.

Consequences:
- Editing `avenize-brand.css` — the file named as the token source in the map —
  changes nothing visible.
- Two of the three PRs in flight (`#845`, `#810`) edit these same files in
  different ways (see `FILE_OWNERSHIP_AND_BLAST_RADIUS.md`).

**The existing gate does not catch this.** `npm run avenize:ui:constitution`
reports `R1 undefined tokens: PASS` and prints "one token layer". R1
(`scripts/check_ui_constitution.py:10`) verifies that every `var(--av-*)` *reference*
resolves to *a* definition. It does not check that a token is defined once, nor that
the definitions agree. A five-way contradiction therefore passes a gate whose name
asserts the opposite — which is why this survived repeated audits.

**Do not add a sixth definition.** Consolidation is directive control B4/A5:
tokens → provider → persistence → shared components → batched module adoption.

---

## 2. User appearance — P0 (missing)

There is **no** `ThemeProvider`, `ThemeContext`, or `useTheme` in `src/`
(verified: the only `theme`-ish grep hits are unrelated — `CurrencyExchange.tsx`,
`useToolAccess.ts`, `FeatureSuggestions.tsx`).

What exists instead is `src/lib/BrandingContext.tsx`:

- Reads/writes `business_branding` — **one row per business**, not per user.
- `theme_mode: 'light' | 'dark' | 'system'` is a column on that business row.
- `setThemeVariables()` writes `--av-primary`, `--av-surface`, `--av-text`,
  `--av-border`, `--av-radius-md`, `--av-font-family` onto
  `document.documentElement` and toggles `document.documentElement.classList`.
- `DEFAULT_BRANDING.primary_color` is `'rgb(6, 74, 143)'`.

Therefore:
1. A user cannot have a personal theme; changing it changes it for every
   colleague in the business.
2. The directive's requirement "keep user appearance preferences separate from
   workspace branding" is **currently impossible** — they are the same object.
3. `#111111` in the stylesheets and `rgb(6, 74, 143)` at runtime are both live,
   which is why screenshots and token audits disagree.

---

## 3. Permission matrix — P1 (duplicated)

| Definition | Location | Shape |
|---|---|---|
| `ROLE_PERMISSIONS` | `src/lib/AuthContext.tsx:47` | `Record<UserRole, string[]>` |
| `ROLE_HIERARCHY` + `PERMISSIONS` | `src/lib/permissions.ts:39` | `Record<Role, number>` + matrix |

Both are imported by real callers: `permissions.ts` by 8 files, `hasPermission`
from `AuthContext` by 8 files. Neither is dead. They can drift independently, and
`AuthContext.ROLE_PERMISSIONS` is the one that ships inside the auth bundle.

Neither is the security boundary — RLS is. Keep that in mind before "fixing" a
disagreement between them by tightening a UI check.

---

## 4. Email — P0 (one bypassing duplicate)

| Path | Location | Uses templates | Writes `email_events` | Notes |
|---|---|---|---|---|
| Canonical | `supabase/functions/email-service/index.ts:129` | yes (`_shared/emailRender.ts`) | yes | supports business-verified From domain |
| Bypass | `supabase/functions/portal-invitation-send/index.ts:5` | **no** — hand-rolled HTML | yes | duplicates the From default and the allowed-host list |

Both call `https://api.resend.com/emails` directly. The bypass means:
- Portal invitation copy cannot be edited in `transactional_email_templates`.
- Two places must be updated for a From-address or domain change.
- `campaign-send` correctly delegates to `email-service` — use that as the pattern.

Note the file is a single minified line; it is genuinely hard to review, which is
its own risk.

---

## 5. Money — P0 (arithmetic missing), P1 (formatting duplicated)

**Formatting, four implementations:**

| Function | Location | Scope |
|---|---|---|
| `formatCurrency` / `formatCompactCurrency` | `src/lib/format.ts:35` | canonical |
| `formatLocalizedCurrency` | `src/lib/localization.ts` | locale-aware |
| `formatNaira` | `src/lib/businessOS.ts:1317` | legacy alias |
| `formatMoney` (private) | `src/pages/OperationalIntelligenceDesks.tsx:80` | page-local |

**Arithmetic, none:** totals are summed inline in floating point:

```
src/pages/FinanceCenter.tsx:94-96, 313, 430, 539, 654
src/pages/FinanceNigeria.tsx:321, 324
src/pages/CashFlow.tsx:53-54
src/pages/Payments.tsx:20
```

**Unit inconsistency:** `payment_transactions.amount_cents` is integer minor
units; business finance columns are bare `amount` numerics in major units. Any
new code that aggregates across both will be wrong by a factor of 100.

This is directive control B2. Do not add a fifth formatter; consolidate toward
`format.ts` for display and a single minor-unit module for arithmetic.

---

## 6. AI orchestration — P2 (intentional split, undocumented until now)

| Path | Files | Job |
|---|---|---|
| Answer | `ask-avenize` + `src/lib/copilotRouter.ts` (250 lines) | deterministic answer from governed data, optional LLM fallback, honest no-data |
| Act | 8 `sarah-*` functions (452 lines total) + `src/lib/sarahOrchestrator.ts` | plan → approve → execute, constitution-gated |
| Adjudication | `src/lib/sarahAdjudication.ts`, `sarah-adjudicate` | evidence sufficiency |
| Snapshot | `src/lib/intelligenceOrchestrator.ts` (25 lines) | `buildIntelligenceSnapshot`, `buildDecisionBrief` |

This split is deliberate (answer vs act) and should be preserved. The risk is a
**third** orchestrator appearing, because three files already have
orchestrator-like names. `copilotRouter.ts` and the `ask-avenize` router are
mirrors by necessity (Deno cannot import `src/`) — if you change one, change both.

Deterministic intelligence is SQL: `business_brain`, `diagnose_business`,
`next_best_action`, `business_value_ledger`.

---

## 7. Entitlements — P0 (five implementations)

| # | Implementation | Location | Plan vocabulary | Consumer |
|---|---|---|---|---|
| 1 | `useEntitlement` (`PLANS`, `FEATURES`) | `src/lib/useEntitlement.ts:41` | `free, starter, team, business, pro, scale` | `People.tsx`, `EntitlementGate` |
| 2 | `useModuleAccess` | `src/lib/useModuleAccess.ts` | n/a (server tiers) | `RequireModule`, `Shell` |
| 3 | `useToolAccess` | `src/lib/useToolAccess.ts` | derived from `business_entitlements.features` | `Shell`, `Dashboard`, `WorkspaceSettings` |
| 4 | `useSubscription` (`PLAN_LIMITS`) | `src/lib/useSubscription.tsx:3-5` | **`free, starter, pro, enterprise`** | `More.tsx:131` |
| 5 | `useSubscriptionData` | `src/lib/useSubscriptionData.ts` | DB-driven (`get_pricing_tiers`) | `Subscription.tsx` |

Implementation **#4 is the dangerous one.** Its `Plan` type has four values, none
of which is `team`, `business`, `scale`, or `professional`. It does:

```ts
const plan: Plan = staff?.plan || 'free'      // unchecked cast of a DB value
const limits = PLAN_LIMITS[plan]              // undefined for team/business/scale
...
if (limits.features.includes('*'))            // TypeError
```

`More.tsx` calls `hasFeature(...)` for 71 module items, so a user whose
`staff.plan` is `team`, `business`, `scale`, or `professional` would throw
`Cannot read properties of undefined (reading 'features')` on `/app/more`.

**Reachability is unconfirmed, and this must not be overstated:** `staff.plan`
has **no column definition in any migration** (only `035_grant_pro_plan.sql`
performs `UPDATE staff SET plan = 'pro'`, guarded by a business-id check). If the
column does not exist, `staff?.plan` is `undefined`, every user resolves to
`'free'`, and the branch never fires. Whether the live database has the column
cannot be determined from the repository. Treat this as a latent P0, verify
against the live schema before writing a fix narrative.

**#1 is a separate risk:** `useEntitlement` carries its own client-side `FEATURES`
and `PLANS` maps. The pricing-constitution gate checks the migration seed,
`Pricing.tsx`, the edge function's `VALID_PLANS`, and `paymentsCore` display
names — it does **not** check `useEntitlement` or `useSubscription`. Two plan
vocabularies are therefore outside the gate that exists to prevent exactly this.

Directive control B5 is the fix: one declarative plan → feature → limit model,
consumed by UI and server checks alike.

---

## 8. Payment providers — P1 (dual stack)

| Provider | Functions | Client reference |
|---|---|---|
| Paystack | `paystack-initialize`, `paystack-verify`, `paystack-webhook`, `paystack-reconcile`, `paystack-reconcile-cron`, `paystack-plan-catalog-sync` | `src/lib/payments.ts` |
| Paddle | `paddle-checkout`, `paddle-verify`, `paddle-webhook` | `src/lib/paddle.ts`, `Premium.tsx:83` (USD), `Subscription.tsx:37` |

Both are reachable from the client: `Premium.tsx` selects Paddle for USD and
Paystack for NGN; `Subscription.tsx` and `App.tsx` branch on `?provider=paddle`.

This is a deliberate currency split, not accidental duplication — but it means
"the payment path" is two paths, and any fix must be applied to both. The ledger
(`payment_transactions`) is shared, which is correct.

Also note `subscription-management` and `subscription-checkout` are two edge
functions in the same domain; confirm which is authoritative before changing
either.

---

## 9. God module — P1

`src/lib/businessOS.ts` is **3,376 lines** and exports roughly 120 types and
functions spanning meetings, payments, governance, intelligence, receipts,
discovery, search, and analytics. It is imported broadly, so it cannot be split
without care, but it is the single largest source of merge conflict risk in the
repository and the reason "where does this live?" has no short answer.

When adding a domain module, prefer `src/lib/<domain>.ts` (the pattern used by
`payments.ts`, `sarahOrchestrator.ts`, `discoveryIntel.ts`) over appending to
`businessOS.ts`.

---

## 10. Verified NOT duplicated (do not "fix" these)

| Concern | Evidence |
|---|---|
| Supabase client | one `createClient` in `src/lib/supabase.ts:19`; edge functions create their own per-invocation clients by design |
| Auth provider | one `AuthProvider` in `src/lib/AuthContext.tsx` |
| Event bus | one `emit_business_event` / `process_business_event` pair |
| Analytics events | one `record_analytics_event` RPC, one client (`eventTracker.ts`) |
| Notifications | one `notifications` table + one bell component |
| Route guard | `RequireAuth` / `OnboardingGate` / `MfaGate` / `RequireModule`, composed, not competing |
| Error capture | `errorCapture.ts` → `platform_error_events`; Sentry is DSN-gated and optional |
| Migration numbering | zero numeric duplicates (`ls | sed | uniq -d` → empty) |

---

## 11. What to do, in order

1. **Do not add anything new** to any concern marked P0 above.
2. Resolve the token cascade (§1) before any brand or appearance work — it is the
   single highest-collision change in the plan and five PRs are already touching it.
3. Build user appearance as a **separate** provider with its own storage
   (user-scoped), leaving `business_branding` as workspace branding only (§2).
4. Consolidate entitlements to one declarative model (§7) and put it inside the
   pricing-constitution gate so a sixth vocabulary cannot appear.
5. Route `portal-invitation-send` through `email-service` (§4).
6. Introduce one money module for arithmetic; keep formatting in `format.ts` (§5).
7. Document the answer/act AI split so a third orchestrator is not created (§6).

Each of these is a separate, independently verifiable change. None of them
requires a new dependency.
