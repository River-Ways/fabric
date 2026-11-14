# DOMAIN: SEARCH

**Purpose:** unified search that respects tenant isolation, permissions, relevance,
recency, and ranking.

**Current state (verified from the implementation branch):** PARTIAL — the unified
`business_search` RPC now searches staff, contacts, leads and tasks within the
server-validated selected business. The Command Palette and Ask Avenize both pass
that business explicitly. Transcript full-text search remains separately
membership-guarded; Riverways `global_search` remains platform-admin scoped;
knowledge search covers title + body.

**Remaining gap:** meetings, objectives, quotes, orders and business-event activity
are not yet included in the unified RPC. Per-entity permission filtering also
needs expansion before those types are added.

**Implemented tenant boundary:**

- ONE RPC: `business_search(p_query, p_types[], p_limit, p_business_id)` —
  SECURITY DEFINER, scoped to the server-validated selected business (never
  cross-tenant). The selected ID must appear in
  `get_current_accessible_businesses()`; omitted IDs are accepted only when
  the caller has exactly one accessible business. Multi-business callers cannot
  fall back to an arbitrary first staff row.
- Entities in scope: staff (people), contacts, leads, meetings, strategic_objectives,
  quotes, sales_orders, tasks, business_events (activities).
- Ranking: exact-match boost > prefix > substring; recency tiebreaker; per-type
  caps so one noisy type can't flood results.
- UI: the command palette becomes the entry point (it already exists — compose,
  don't add a new page per Constitution Article III).
- All results link to canonical routes; no result leaks a record the user can't open
  (RLS is the backstop; the RPC pre-filters).

**Permissions:** membership-guarded; per-type authorization (e.g. payroll-adjacent
entities never in scope).

**Events:** search queries may emit usage events (feature adoption) — fire-and-forget.

**Failure states:** empty query → no call; no results → honest empty state.

**Security:** threat model §4/§5 (IDOR/tenant escape) — the allowlist + business
scoping is the control.

**Tests required before shipping:** cross-tenant denial, per-type permission,
ranking contract, empty-query no-op.

**Definition of Done:** one search entry point, tenant-safe, permission-respecting,
with ranked results across the scoped entity set.
