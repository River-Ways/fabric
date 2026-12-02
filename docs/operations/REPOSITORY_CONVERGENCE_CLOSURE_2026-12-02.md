# REPOSITORY CONVERGENCE CLOSURE — 2026-12-02

**Branch:** `docs/agent-repo-map-and-blast-radius`
**Baseline:** `a03177d`
**Mode:** read-only production investigation; repository changes committed; no
production DDL, DML, migration, deployment or write.
**Rule applied throughout:** a successful function response is never treated as
evidence of functionality without reading its implementation.

---

## The finding that reframes the whole exercise

The 13 frontend-visible column gaps are the small end of the problem.

I built the expected schema by parsing `CREATE TABLE` and `ALTER TABLE … ADD
COLUMN` across all 469 migrations, then compared it to the live catalog for the
246 tables the frontend reads.

| Measure | Value |
|---|---|
| Frontend tables | 246 |
| Parsed from the chain | **240** |
| No parseable `CREATE TABLE` found | 5 |
| Absent live | 1 |
| **Tables whose parsed shape is fully present live** | **159** |
| **Tables missing ≥1 expected column** | **81** |
| **Total expected columns missing live** | **502** |

**These are not all "missing columns". Many are different designs.** Three
examples, verified column by column:

| Table | Live has | Chain expects |
|---|---|---|
| `announcements` | `target_type`, `target_ids`, `target_roles` | `target_audience`, `target_staff_ids`, `target_department_id` |
| `assets` | `purchase_price`, `location_details`, `useful_life_years`, `residual_value` | `purchase_cost`, `location`, `default_life_years`, `default_residual_value` |
| `business_branding` | `brand_name`, `tagline`, `brand_pattern` | `custom_name`, `custom_tagline` |

Applying migrations to these tables would **add a second representation of the
same fact**, leaving live holding both `purchase_price` and `purchase_cost` with
no rule about which is authoritative. That is the defect class this repository
keeps re-finding, and it is what "convergence" would produce if it were done by
applying the chain.

**Consequence for WS4:** the six migrations are not a convergence plan. They are
a frontend-compatibility plan. The two objectives must be separated explicitly,
or the "fix" creates the next audit.

---

## WS3 — Comment Intelligence: readiness package (not applied)

### What the migration actually does

`20261008200000_shadowed_schema_column_repair.sql` repairs **four** objects, not
one:

| Object | Live state | What the migration does |
|---|---|---|
| `comments` | **only** `id, business_id, created_at` | adds 13 columns (`user_id`, `content`, `content_html`, `entity_type`, `entity_id`, `depth`, `mentions`, `reactions`, `is_edited`, `is_deleted`, `edited_at`, `updated_at`) + `parent_id` + 4 indexes + 4 RLS policies |
| `activity_timeline` | **only** `id, business_id, created_at` | same class of repair + RLS |
| `notification_preferences` | exists; Notifications writes 24 `in_app_*`/`email_*`/`sms_*` columns that exist nowhere | adds them + 3 own-row policies |
| `comment_attachments` | **absent** | creates table, 2 indexes, 3 policies, grant |
| `files` bucket | **absent** (live buckets: announcements, Avatar, avatars, brand-assets, capture-attachments, data-exports, documents, expense-receipts, meeting-captures, meeting-recordings, receipts, signatures) | creates the bucket + 4 storage policies |
| `sanitize_comment_mentions`, `notify_comment_mentions` | absent | creates both + triggers |

### Readiness verdict

- **Dependencies present:** `comments`, `activity_timeline`,
  `notification_preferences`, `file_attachments` all exist live, so every FK
  target resolves. `comment_attachments` FKs reference `businesses`,
  `comments`, `file_attachments` — all present.
- **The migration is additive and idempotent:** `ADD COLUMN IF NOT EXISTS`,
  `CREATE TABLE IF NOT EXISTS`, `DROP POLICY IF EXISTS` before every
  `CREATE POLICY`. It never drops or renames.
- **It fails loudly rather than half-building:** a final assertion block raises
  if the canonical shape cannot be reached.
- **NOT NULL is conditional:** applied only when no existing row would violate
  it; otherwise the columns stay nullable with a `RAISE NOTICE`. Live `comments`
  rows would violate it, so the columns will land nullable — correct behaviour,
  and the reason the migration is safe on populated tables.

**Blockers to flag before applying:** the `files` bucket does not exist, so the
four storage policies are new surface, not an update — confirm the frontend
uploads to `files` and not to `documents`. The 24 preference columns change what
"Save preferences" writes; verify the page's payload matches the column names
before applying, or it will swap one 42703 for another.

**Recommendation:** apply as one unit. Splitting it leaves `comment_attachments`
pointing at a `comments` table with no `content` column.

---

## WS4 — Migration drift: which files actually fix anything

All six files were checked for whether re-applying them would add the missing
columns.

| Migration | Columns | `ADD COLUMN IF NOT EXISTS`? | Re-applying fixes it? |
|---|---|---|---|
| `20260903150000_production_contract_reconciliation` | 5 (`demand_activity.*`) | yes (14/14 statements) | **Yes** |
| `038_critical_infrastructure` | 2 (`entity_type` pair) | yes (6/6) | **Yes** |
| `031_business_infrastructure` | 1 (`cost_centers.name`) | yes (2/2) | **Yes** |
| `032_fix_plan_pricing` | 1 (`staff_benefits.staff_id`) | yes (7/7) | **Yes** |
| `012_custom_branding` | 2 (`custom_name`, `custom_tagline`) | **no** — inside `CREATE TABLE IF NOT EXISTS` | **No — silent no-op** |
| `20260818500000_meeting_recording_capture_phase_b` | 1 (`meeting_captures.deleted_at`) | **no** — inside `CREATE TABLE IF NOT EXISTS` | **No — silent no-op** |

Two of the six cannot be fixed by applying them. That is the shadowed-column
class again, and it is why a repair migration was written (below).

### Added: `…_repair_shadowed_branding_and_capture_columns.sql`

Adds `business_branding.custom_name`, `business_branding.custom_tagline`,
`meeting_captures.deleted_at`, plus a partial index on live captures. Additive,
idempotent, no invented values (NULL means "no override" / "not deleted").
Parses clean under `pglast`. **Not applied.**

---

## WS1 — Cost governor: the stub now says so

`cost_governor()` and `cost_governor(uuid)` returned
`{"authorized":true,"status":"ok","actions":[]}` unconditionally — a governance
function reporting a passing grade it never computed.

Added `…_cost_governor_semantics.sql`: same shape, same membership guard, but
`status: 'not_implemented'`, `limits: []`, `ledger: []` and an explicit `note`.
The owner page reads `limits`/`ledger` and renders honest empty states; it does
not read `status`, so nothing breaks. **Not applied.**

**Deliberately not built:** the five-table governor. `ask-avenize` calls no paid
provider (0 references to any provider endpoint), so there is no per-token spend
to govern. The 100/day cap is enforced in the edge function. Building the
original architecture would be infrastructure for a cost that does not exist.

**Still open:** the cap is count-then-insert across two round trips, so N
concurrent requests can all read 99 and proceed. Making it atomic needs a single
statement or an advisory lock. Not done — it needs a decision on whether the
overshoot matters, not more investigation.

---

## WS5 — Full schema integrity: coverage stated, not claimed

| Coverage | Value |
|---|---|
| Tables compared | 240 / 246 (97.6%) |
| Tables with every expected column present | 159 |
| Tables with ≥1 expected column missing | 81 |
| Expected columns missing | 502 |
| Parser false positives removed | 7 (`WHEN`/`THEN`/`ELSE` from `CASE` bodies) |
| **Types compared** | **No** |
| **Nullability, defaults, constraints, indexes, FKs compared** | **No** |

The comparison is **column-name presence only**. Types were parsed but not
diffed, because the chain mixes domains, aliases (`int`/`integer`, `decimal`/
`numeric`) and `serial` families, and a naive diff produces false mismatches that
would be worse than no result. That work remains.

**What is established:** 81 of 246 frontend tables have a live shape that differs
from the chain's declaration, and at least three of those are different designs
rather than missing columns.

---

## Branding and appearance — verified, and not built

The user requirement is a coherent appearance system (light/dark/system, user
accent, persistence, contrast). Measured on `main`:

| Requirement | State |
|---|---|
| Appearance provider (`ThemeProvider`/`useAppearance`/`colorScheme`) | **absent** — 0 occurrences in `src/` |
| Dark mode (`prefers-color-scheme`, `data-theme`, `.dark`) | **absent** from the stylesheets |
| Single `--av-primary` | **5 definitions, 3 different values**: `#155bb4`, `#111111` ×3, `var(--av-brand-navy)` |
| Workspace branding separate from user appearance | `BrandingContext` exists for workspace branding only; no user-scope layer |

So the branding columns are the smaller half of the problem: adding
`custom_name`/`custom_tagline` makes two columns exist; it does not make the
appearance system work. The token layer currently resolves `--av-primary` to
navy, near-black or blue depending on import order.

**Recommendation:** treat appearance as its own workstream with its own
acceptance criteria (light/dark/system, accent propagation, contrast, survival
across module navigation). Do not mark branding converged because two columns
were added.

---

## Definition of done — status

| Item | Status |
|---|---|
| Repository changes committed | **Yes** (this commit) |
| Tests pass | **Yes** — `tsc -b` clean, new guard 2/2, migrations parse |
| Production migration readiness established | **WS3 yes; WS4 yes; WS1 yes** |
| No unresolved issue represented as closed | **Yes** — each open item is listed |
| Independent certification | **Not performed** |

## Open items, in severity order

1. **Apply `20261008200000`** — comments, timeline and notification preferences
   are non-functional in production today. One migration, four objects.
2. **Apply the shadowed-column repair** — the two columns no re-apply can fix.
3. **Decide the schema divergence** — 81 tables, 502 columns, some of them
   different designs. Applying migrations here creates duplicate representations
   unless the canonical shape is chosen first.
4. **Apply the cost-governor semantics** — stop reporting `ok`.
5. **Atomic quota** — if the overshoot matters.
6. **Appearance system** — unbuilt; separate workstream.
7. **Type/nullability/constraint/FK comparison** — the remaining half of WS5.

No convergence is declared.

