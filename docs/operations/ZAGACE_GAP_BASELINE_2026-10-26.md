# Developer 3 — Zagace capability-gap assessment: BASELINE + a P0 migration blocker

Directive: evidence-backed capability matrix first, before choosing a subsystem.
This is that first deliverable. It also found a P0-class blocker that belongs to
Developer 2, not to the competitive analysis.

## 1. Environment honesty

**Competitive research is BLOCKED.** Tavily returned HTTP 432 (plan usage limit)
for both search and extract, and the extract endpoint rejected the URL. I did
**not** substitute recollection for sources. No Zagace claim below is asserted as
verified; the Zagace column is left UNVERIFIED and the directive's own
requirement — "record the source URL, what the source actually establishes, and
any uncertainty" — cannot be met until research access is restored. Fabricating a
competitor's feature list to fill a table would be the exact failure the
directive forbids.

What I *can* do rigorously is the Avenize column, which is the one that decides
what to build. That is where the value is: the directive's stated purpose for the
matrix is "prevents spending time rebuilding features Avenize already has."

## 2. Repository baseline (verified)

| Item | Value |
| --- | --- |
| Branch | `fix/app-relability-uiux-closure` |
| HEAD | `c9663a0` |
| Working tree | clean |
| Registered routes | 173 |
| Page components | 157 |
| Migrations | 466 |
| Unit tests | 1404 passing (155 files) |

## 3. Avenize capability matrix (code-verified)

Statuses are from implementation evidence, not from a filename existing. Each was
checked with a search that tolerates the `public.` prefix — an early pass with a
strict `CREATE TABLE IF NOT EXISTS <name>` pattern reported `vendors`,
`purchase_orders`, and `purchase_order_items` as ABSENT when all three exist in
`045_purchase_vendor_workflow.sql`. That is the exact false-negative the directive
warns about, and it was caught before it reached the matrix.

| Capability | Avenize status | Evidence |
| --- | --- | --- |
| CRM | **WORKING** | `deals`/`contacts` tables; `CRM.tsx` routed; module-gated |
| Projects & tasks | **WORKING** | `projects`, `tasks`; both routed and gated |
| HR / personnel | **WORKING** | `staff`, `staff_contracts`; `HumanResources.tsx` |
| Invoicing | **WORKING** | `invoices`, `invoice_items`; `create_invoice` RPC (server-side totals) |
| Inventory & stock | **WORKING** | `inventory`, `stock_movements`, `products` |
| Purchasing & suppliers | **WORKING** | `vendors`, `purchase_orders`, `purchase_order_items`, `goods_receipts`; `PurchaseOrders.tsx` + `Vendors.tsx` |
| Payroll | **WORKING** | `payroll_runs`, `payroll_entries` (031), `payroll_records` (046) |
| Double-entry accounting | **PARTIAL** | `journal_entries`, `journal_lines`, `account_balances`, `get_trial_balance`, `create_journal_entry` (010); `Accounting.tsx` consumes them — **but see the P0 blocker below** |
| Executive reporting | **WORKING** | `ExecutiveCockpit.tsx`, `MonthlyReview.tsx`, `OwnerIntelligence.tsx`, `Reports.tsx` |
| AI / decision intelligence | **WORKING (deep)** | 25 `src/lib/*Intelligence*` modules + `copilotRouter`, `business_brain`, `diagnose_business` |
| Modular app ecosystem | **WORKING** | `module_plan_tiers`, `module_status`, `business_entitlements`, `can_access_module` |
| Marketing campaigns | **PARTIAL** | `email_campaigns` (009), `email_contacts`, `Campaigns.tsx` — sends exist; no segmentation table |
| Marketing segmentation | **MISSING** | No `segments`/`customer_segments` table anywhere; `email_campaigns.tags TEXT[]` is the only grouping |
| Mobile | **WORKING (shell)** | `capacitor.config.ts`; single Capacitor app (Expo retired, Session 63) |
| Offline | **PARTIAL** | `public/sw.js` offline fallback for navigations; no write queue/conflict resolution |
| Industry-specific apps | **UNVERIFIED** | Not assessed — no evidence gathered either way |

**Correction to the ChatGPT analysis's framing.** It listed inventory, accounting,
payroll, and marketing automation as likely Avenize gaps. Verified: inventory and
payroll are WORKING, accounting is PARTIAL-but-present, and only marketing
segmentation is genuinely MISSING. Building those first would have rebuilt
existing modules.

## 4. P0 BLOCKER — `can_access_module` cannot be applied to the live database

This is a **third** distinct failure mode, not the overload class I corrected
earlier. It is a hard error, so the migration chain stops.

**Live signature:** `can_access_module(p_business_id uuid, p_module_key text)`
returns **`jsonb`**, body reads `business_entitlements.features` and returns
`jsonb_build_object('can_access', …, 'entitled', …, 'ready', true)`.

**Committed signature** (`20260101000005_two_flag_module_gate.sql:62`): same
argument list, returns **`TABLE(can_access boolean, entitled boolean, ready
boolean, min_tier integer, current_tier integer)`**.

Same argument list, different return type. Rehearsed on disposable postgres:15:

```
ERROR:  cannot change return type of existing function
HINT:  Use DROP FUNCTION can_access_module(uuid,text) first.
```

`CREATE OR REPLACE` cannot change a return type, and the migration contains **no
`DROP FUNCTION`** before that `CREATE`. So applying the chain to the live
database **fails at this statement** — and because it is inside a migration, it
stops everything after it.

Two further facts:
- The live body appears in **no committed migration** (`grep` for its distinctive
  `RETURN jsonb_build_object('can_access'` finds nothing repo-wide). It was
  applied out-of-band. This is drift in the opposite direction from the usual
  case: live is *ahead* of the chain here, not behind.
- The live body **does not read `module_status` at all**, and live `module_status`
  holds only **1 row** (`discovery`) against the 22 the seed defines. I initially
  read that as "the module gate denies everything" — **that was wrong**, and I am
  recording the error because it matters: the live gate never consults that table,
  so it returns `ready: true` for everything and the single row is inert. The
  frontend also tolerates both return shapes (`Array.isArray(data) ? data[0] : data`),
  so today's app is not broken by this.

**Why it still blocks:** the chain cannot be applied, so no other migration
repair can land either. `module_status`/`module_plan_tiers` being 1-row means the
two-flag gate's intended safety net ("ready=true ONLY where the module persists
real data") is not in force live — every module reports ready unconditionally.

**Repair (Developer 2 scope, NOT written, NOT applied):** an explicit
`DROP FUNCTION can_access_module(uuid, text)` before the canonical `CREATE`, in a
migration that sorts after both, with the canonical definition restored in the
same transaction so the function is never absent. Whether the canonical TABLE
return is even wanted must be decided first — the live jsonb shape is what the
deployed frontend currently reads, so this is a contract decision, not a syntax
fix.

## 5. Deliverables status

| Deliverable | Status |
| --- | --- |
| A. Executive comparison | **BLOCKED** — no Zagace sources available |
| B. Capability matrix (Avenize column) | **PASS** — code-verified above |
| C. Prioritized backlog | **PARTIAL** — one real gap found (segmentation) |
| D. Implementation evidence | N/A — no implementation attempted this pass |
| E. Security/regression assessment | **PASS** — no code changed |
| F. Next best task | the `can_access_module` return-type reconciliation |

**No implementation slice was attempted.** The directive's step 6 requires
selecting "the highest-value gap that can be implemented safely without
interfering with release-critical work" — and the honest finding is that the
highest-value item is a migration-chain blocker, which is not mine to implement
and is not safe to guess at. Writing a new feature on top of a chain that cannot
be applied would be building on sand.

Environment: live probes **read-only**; the return-type rehearsal on a disposable
postgres:15. No production write, migration, deploy, merge, or billing change.
Ads Gate **NO-GO**; production freeze intact.
