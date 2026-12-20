# Feature directory — catalogue review packet (2026-12-19)

Prepared for the owner's catalogue decision. This is the one consolidated packet
requested: what changed since the decision, the independent validation of every
`available` claim, the two defects found, and what is still the owner's call.

Nothing here has been merged to `main`, deployed, or applied to production.

## 1. Changes made since the decision

| Item | Change |
| --- | --- |
| Protocol duplication in #990 | Removed. `DEVELOPMENT_AUTHORITY_PROTOCOL.md` is no longer on the feature branch, `AI_DEV_OPERATING_SYSTEM.md` is back to `main`, and `AGENTS.md` carries only the feature work. #990 is now feature-only. |
| Multi-business attribution | Fixed. `register_feature_interest` and `my_feature_interest` no longer fall back to "first staff row". Omitting the business is allowed only for a member of exactly one business; a multi-business member must state which business (SQLSTATE 22023 `business_id_required`). |
| Catalogue claims | Independently validated against the repository, then two false claims corrected. |
| Regression tests | New database suite (11 assertions) and a claim check that runs in the unit suite. |

## 2. The multi-business defect

Old behaviour, reproduced on a migrated database: a user belonging to business A
(since January) and business B (since February) who called
`register_feature_interest('crm')` without a business had the row written against
**A** — the earliest staff row — regardless of which business they were working
in. The explicit path was already correct; only the fallback was ambiguous.

Rule now enforced:

- explicit business → membership verified, then used;
- omitted business, exactly one membership → that business;
- omitted business, more than one membership → refused (`22023`), nothing written;
- omitted business, no membership → refused (`42501`).

The read RPC follows the same rule, so a caller cannot silently read the wrong
tenant's interest either.

**Negative control:** restoring the previous function body makes the new suite
fail at `FAIL multi-business member registered without a business`. With the fix
the suite passes 11 assertions.

## 3. Independent validation of every `available` claim

The check reads the real catalogue, `App.tsx`, `useToolAccess.ts` and every
migration. For each available feature it requires a registered route, a real
tool key, a seeded module, and — the part that mattered — a module the gate will
actually open.

| Feature | Route | Route registered | Tool | Module | Module ready | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| Dashboard | /app | yes | dashboard | — | — | ok |
| CRM | /app/crm | yes | crm | crm | yes | ok |
| Finance | /app/finance | yes | finance | finance | yes | ok |
| Accounting | /app/accounting | yes | finance | finance | yes | ok |
| People | /app/people | yes | people | hr | yes | ok |
| Inventory | /app/inventory | yes | inventory | inventory | yes | ok |
| Tasks | /app/tasks | yes | tasks | tasks | yes | ok |
| Projects | /app/projects | yes | projects | projects | yes | ok |
| Calendar | /app/calendar | yes | calendar | calendar | yes | ok |
| Documents | /app/documents | yes | knowledge | knowledge | yes | ok |
| Knowledge | /app/knowledge | yes | knowledge | knowledge | yes | ok |
| Communications | /app/chat | yes | chat | chat | yes | ok |
| Campaigns | /app/campaigns | yes | campaigns | crm | yes | ok |
| Notifications | /app/notifications | yes | — | — | — | ok |
| Meetings | /app/meetings | yes | meetings | — | — | ok |
| Approvals | /app/approvals | yes | approvals | approvals | yes | ok |
| Quotes | /app/quotes | yes | crm | crm | yes | ok |
| Orders | /app/orders | yes | crm | crm | yes | ok |
| Payments | /app/payments | yes | finance | finance | yes | ok |
| Procurement | /app/procurement | yes | inventory | procurement | yes | ok |
| Legal | /app/legal | yes | — | legal | yes | ok |
| Risk register | /app/risks | yes | — | self_audit | yes | ok |
| Sarah AI | /app/ask | yes | dashboard | — | — | ok |
| Business insights | /app/intelligence | yes | dashboard | intelligence | yes | ok |
| Business health | /app/cockpit | yes | dashboard | cockpit | yes | ok |
| Performance intelligence | /app/sales-performance | yes | crm | crm | yes | ok |
| Industry intelligence | /app/market | yes | dashboard | market | yes | ok |
| Discovery intelligence | /app/discovery | yes | social | discovery | yes | ok |
| Owner intelligence | /app/owner-intelligence | yes | dashboard | self_audit | yes | ok |

available entries: 29
claim failures: 0
gated off (module ready=false): 0
module without a plan tier: 0

Two entries failed the last test before this review:

| Entry | Why it was false | Action |
| --- | --- | --- |
| Reports | `module_status.ready = false` (reads mock aggregates), so `RequireModule` refuses `/app/reports` for every customer | Moved to **Coming**, status *In development*, route removed |
| Automations | `module_status.ready = false`, so the gate refuses `/app/automations` for every customer | Moved to **Coming**, status *In development*, route and public page removed |

Readiness was read from the migrated database, not from a comment:

```
reports=false   automations=false   crm=true   finance=true   ...
```

Removing Automations from the catalogue made the existing public-boundary tests
fail, which is the mechanism working. The public surface was then corrected:

- `public/features/automations/` deleted;
- its sitemap entry, `llms.txt` line, `/features` card and JSON-LD entry removed;
- the marketing home card removed;
- "Automations" dropped from the `/features` description and workspace list;
- Worker allowlist and build-artifact list updated (37 marketing routes, 48 checks).

## 4. Migration review

`20261219090000_feature_interest.sql`

- `feature_interest` — one row per (business, user, feature), `unique` constraint,
  cascade on business delete, RLS on.
- Policy: `select` own rows only. No insert/update/delete policy — the table is
  written exclusively through the security-definer RPC, so a restored table grant
  still cannot write (asserted in the suite).
- `register_feature_interest(text, text, uuid)` — authentication required,
  membership verified, input length caps, idempotent upsert, returns the row.
- `my_feature_interest(uuid)` — own rows for one business.
- Grants: `authenticated` only; `public`/`anon` revoked. Re-asserted in
  `zzzzzzzz…_feature_interest_privilege_closure.sql`, which sorts last, because
  the blanket `GRANT EXECUTE ON ALL FUNCTIONS` in `998_…` would otherwise re-grant it.

Rehearsed on a disposable `postgres:15`: the full chain applies **471/471 with 0
failures**, the migration is idempotent (applied twice), and the new suite passes
against the fully migrated database.

## 5. What remains the owner's decision

1. **The 29 available entries.** Every one now names a registered route, a real
   tool, a seeded module and a plan tier. Whether each description is the claim
   you want to make publicly is a product judgement, not a testable one.
2. **The 5 Coming entries** (including the two moved here). They are shown to
   signed-in users only and carry no route, so they cannot be mistaken for
   usable.
3. **The 42 ecosystem entries.** Direction only. They are marked Post-Ads and
   excluded from interest registration; nothing about them is validated because
   nothing about them exists yet.
4. **The public `/features` page now lists 7 detail pages**, not 8. If you want
   the eighth back, it needs a module that is actually switched on.

## 6. Verification

| Gate | Result |
| --- | --- |
| Type check | 0 errors |
| Unit tests | 1424 passed (151 files), including 4 new claim tests and 7 directory render cases |
| Database suite | 11 assertions pass; fails when the old fallback is restored |
| Full migration chain | 471/471 applied, 0 failures; migration idempotent |
| Catalogue claims | 29 available, 0 failures, 0 gated, 0 untiered |
| Accessibility (axe, WCAG 2 A/AA) | 0 violations on `/features`, `/features/crm`, `/pricing`, `/security` |
| Build | clean; artifact check 48/48 (37 marketing routes) |
| Design / dead-UI / schema-drift / pricing | all pass |
| CI | not available — GitHub Actions allocates no runner (`runner=''`, `steps=0`); local gates stand in |

## 7. Not done

- No merge, no deployment, no production migration, no secret or DNS change.
- The public marketing home still mentions "approvals" alongside automations in
  prose; the card linking to the removed page is gone.
