# LIVE DATABASE STATE — 2026-12-02

**Status:** first measured account of the live schema, replacing a year of
"blocked on credentials" claims.
**Method:** read-only session (`set_session(readonly=True)`) over
`SUPABASE_DB_URL`, which is present in this environment. Every query below is a
`SELECT` or a `to_reg*` lookup. Nothing was written.
**Baseline:** `main` @ `ee85366`, contract manifest 1,205 objects.

---

## 0. Correction

Previous sessions — and my own earlier statement in this session — recorded that
`SUPABASE_DB_URL` was absent and that live verification was therefore
impossible. That was wrong. The variable is present; `psql` is not installed and
there is no root, but `psycopg2` reaches the database directly. The blocker was
tooling, not credentials.

---

## 1. The live migration ledger does not describe this repository

| Measure | Value |
|---|---|
| Versions recorded live | 494 |
| Version format | all 14-digit timestamps |
| Live versions with **no** corresponding repo file | **431** |
| Repo migrations with **no** matching live version | **360** |
| Repo migration files | 469 (423 with a numeric prefix) |

The two histories cannot be reconciled by version string. The live database was
not built by replaying this chain; it was built by some other sequence of
applies that assigned different identities to overlapping work.

**Consequence:** "is migration N applied?" is not answerable from the ledger for
any of the legacy numbered files. The only valid convergence test is a schema
comparison.

---

## 2. Schema convergence, measured against the committed contract

Every object in `supabase/contract/production_contract.json` was looked up live
(`to_regclass` for tables/views, `pg_proc` by name for functions,
`storage.buckets` for buckets).

| | Count |
|---|---|
| Contract objects | 1,205 |
| Present live | **1,086 (90.1%)** |
| Missing live | **119** |
| — tables | 43 |
| — functions | 74 |
| — views | 1 |
| — buckets | 1 |

### Where the missing objects come from

| Defining file | Missing |
|---|---|
| `039_operations_backbone.sql` | 16 |
| `023_company_home_blocks.sql` | 10 |
| `20260824170000_cost_governor.sql` | 9 |
| `040_payments_email_whatsapp.sql` | 7 |
| `109_event_catalog_completion_and_repairs.sql` | 6 |
| `zz_rpc_role_authorization_closure.sql` | 6 |
| `037_analytics_events_system.sql` | 5 |
| `038_critical_infrastructure.sql` | 4 |
| `20261008200000_shadowed_schema_column_repair.sql` | 4 |
| `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | 4 |
| `999_security_fixes.sql` | 4 |
| `045_purchase_vendor_workflow.sql` | 3 |

By era: **89 of the 119 are defined in legacy `0NN` files**, 30 in 2026-dated
files. The missing set is therefore dominated by early work that live reached
under a different name or shape, not by recent work that was never applied.

### Named examples

Missing functions include `can_access_channel`, `can_export_business_data`,
`can_act_on_approval`, `can_manage_handoff`, `check_api_key_usage`,
`cancel_account_deletion`, `audit_procurement_event`. Missing tables include
`comment_attachments`, `department_members`, `organogram_nodes`,
`email_bounces`, `email_clicks`, `cost_allocations`.

### Follow-up: `can_access_channel` is absent but *not* missing functionality

I checked whether the absence breaks anything, because the obvious reading — a
missing authorization helper means dead channel messaging — is wrong here.

- `can_access_channel` does not exist live.
- **No live policy references it** (0 rows in `pg_policies`).
- Live instead uses `is_channel_member(p_channel_id uuid)`, which **is**
  `SECURITY DEFINER`, so the policy cycle the repository fixed with
  `can_access_channel` is broken a different way, on a different function name.
  `messages` visibility reads `channel_members`, which resolves through
  `is_channel_member` and terminates.

So live and the repository implement the same behaviour under different names.
That is the general lesson: **"missing by name" is not "missing functionality"**
in this database, because live has a parallel implementation history. The 119
should be triaged by behaviour, not by name, and the count is an upper bound on
what is actually absent.

---

## 3. What this proves and what it does not

**Proves:** these 119 objects do not exist under these names in schema `public`
(or `storage.buckets` for the bucket). 1,086 do.

**And a strong caveat, established by the follow-up below:** absence by name does
not imply absence of behaviour. `can_access_channel` is absent and the feature
still works, because live uses `is_channel_member` instead. The 119 is therefore
an **upper bound** on genuinely missing capability, not a count of broken
features.

**Does not prove:**
- That the 1,086 are *correct*. Existence is not shape: a table can exist with
  the wrong columns and a function with the wrong signature. The column-level
  probe in `scripts/verify_production_columns.py` covers that separately and has
  not been re-run here.
- That the 119 are broken features. A missing `can_access_channel` may have been
  replaced by an inline policy on live. What is proven is that the repository and
  the database disagree, which is itself the defect.
- Anything about row data.

---

## 4. #724, answered

`20260818130000_reconcile_duplicate_tables.sql` is **not in the live ledger**
(0 rows), but its **effects are present**: `recurring_costs` does not exist,
`payroll_items` does, `payroll_entries` does not.

So the live database already reflects that file's *old* semantics and will never
re-run it. Rewriting the file changes nothing in production; it changes only what
a fresh database does — which is the case the rewrite improves. The rewrite is
safe for production and better for fresh replays. What it needs is provenance in
the PR body, not permission.

---

## 5. Next actions

1. **Decide whether the 119 are release-blocking.** Start with
   `can_access_channel`, because a missing authorization helper is either dead
   functionality or an inline replacement that nobody has reviewed.
2. **Re-run the column probe** (`scripts/verify_production_columns.py`) against
   this connection, so shape is measured alongside existence.
3. **Stop treating the live ledger as evidence of application.** It has 431
   entries that map to nothing in the repository. Any future claim about "what is
   applied" must be a schema query, not a ledger query.
4. **Record the tooling fact**: the database is reachable from an agent session
   without root and without `psql`. That removes a blocker that has been carried
   for months.

