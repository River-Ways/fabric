# Explore Avenize — independent pre-commit review

Date: 2026-12-19
Scope: the 22-file working tree for the feature-directory implementation of the unified feature catalogue,
the public `/features` directory, the authenticated `/app/features` directory,
and the tenant-scoped feature-interest persistence.
Reviewer: independent pass over the working tree (no commit, no push, no deploy,
no production migration applied).

## Verdict

**Implementation: complete and locally verified.**
**Production readiness: not established.** The live database has not been
migrated and the new pages are not deployed. Both are owner actions and were
deliberately not performed.

| Stage | State | Evidence |
|---|---|---|
| Working tree | Implementation complete | 22 files, review below |
| Unit / type / build | Verified | 1410 tests, tsc 0, build clean |
| Fresh PostgreSQL | Verified | migration + closure applied twice; 13-assertion matrix |
| Full migration chain | Verified | 471/471 apply on a fresh `postgres:15`, 0 failures |
| Public page in a browser | Verified | 200, 11 cards, 0 console errors, 0 overflow at 1280/375/320 |
| Directory render test | Verified | 7 cases: layers, access mapping, interest, unavailable interest, search |
| Public page accessibility | Verified | 0 WCAG A/AA violations (axe) at all three widths |
| Live database | **Outstanding** | needs `SUPABASE_DB_URL` |
| Public deployment | **Outstanding** | `avenize.com/features` currently 404 (previous release) |
| Authenticated interest flow | **Blocked** on the live migration | RPC absent → UI says unavailable |
| Owner review of this branch | **Pending** | branch prepared, not merged |

## 1. Canonical catalogue is the only source of descriptions and status

Verified, then enforced.

- `src/lib/featureCatalogue.ts` is the only place a feature has a name,
  summary, problem, outcomes, related features, status, route, public path,
  tool key and module key. The authenticated page renders it directly.
- The public page is hand-authored HTML (it must be, to be indexable), so its
  card copy was a drift risk. It **had already drifted**: the Accounting card
  said "The bookkeeping structure behind the numbers." while the catalogue said
  "Bookkeeping structure behind the numbers: accounts, journals and
  statements." Fixed in favour of the catalogue.
- A parity test now parses every public card and asserts the name and
  description equal the catalogue entry, and that the set of cards equals the
  set of released features with a `publicPath`. Independent edits fail CI.
- The "released tools" prose list is also checked: every name in it must be a
  real released feature, so a marketing name cannot be invented.
- Statuses exist only in the catalogue; the public page groups by "Available
  today" and does not restate per-feature status.

## 2. Public renderer cannot leak Coming or Ecosystem entries

Verified, then enforced with a negative control.

- Before this review the public page **did leak 17 ecosystem capability names**
  ("Ads Studio", "Sponsored Demand", "Audience Intelligence", "Online
  storefronts", "Customer portals", "Courses", "AI agents", "Developer
  platform", "Partner ecosystem", …) in its post-Ads prose. Rewritten at area
  level only.
- New tests assert that the post-Ads section names no Coming or Ecosystem
  entry, that no unreleased feature appears as a heading, link, `<title>`,
  meta `content`, `href`, key or public path anywhere in the public HTML, and
  that the sitemap contains only released public paths.
- Negative control: injecting "Products, Services and Suppliers" into the
  post-Ads section fails the test with the exact name; restoring passes.
- Metadata is self-consistent: canonical, `og:url` and JSON-LD all point at
  `https://avenize.com/features`; robots is `index,follow`.
- The authenticated directory is unreachable to crawlers: `/app` is disallowed
  in robots.txt and the app host returns `x-robots-tag: noindex, nofollow`
  (verified against the live app host).
- Honest boundary: the Coming/Ecosystem strings ship inside the SPA bundle,
  because the authenticated page is client-rendered. They are not rendered on
  any public route and not present in public HTML, metadata, sitemap or the
  index. Treating the roadmap as secret would require server-rendering it
  behind auth; that is not what the visibility rule asks for.

## 3. Access decisions use entitlements, role and module readiness

Verified by tracing the inputs, not by reading the labels.

- `isToolAuthorized` = privileged role **or** the tool in `authorizedTools`,
  which is the business's real `business_entitlements.features` intersected
  with functional-role tools for non-privileged staff.
- Module readiness is the server's `list_accessible_modules`
  (`can_access = entitled AND ready`), not a client guess.
- `ownerOnly` features additionally require an owner/admin role.
- Visibility grants nothing: the route is still guarded by `RequireModule` +
  `RequireAuth`, and RLS remains the authority. A feature shown as "Open" only
  links to a route the user can already reach.
- **Defect found and fixed (D4):** the page treated "the module RPC returned an
  empty set" as "unknown". That is only correct for a failure. An empty
  successful answer means nothing is accessible, and the UI should say so.
  `useAccessibleModules` now exposes `resolved`, derived per business, and the
  page requires `resolved` before treating the set as authoritative. A failed
  RPC still fails open (no invented restriction) because the route gate is the
  real boundary.

## 4. Interest RPCs, RLS, grants, tenant derivation, idempotency, ordering

Reviewed and re-tested against a fresh `postgres:15`.

- **Defect found and fixed (D1):** `register_feature_interest` derived the
  business with `get_current_staff() ... LIMIT 1`. A person who belongs to
  several businesses (subsidiaries) would have interest recorded against an
  arbitrary tenant. The RPC now takes `p_business_id` and verifies a real staff
  row for that business; the client passes the active business from
  `useActiveBusinessId`. `my_feature_interest` takes the same argument and
  returns nothing for a business the caller does not belong to.
- **Defect found and fixed (D5):** `feature_key` and `note` were unbounded. The
  RPC now rejects blank keys, keys over 120 characters and notes over 1000
  characters with `22023`; matching `CHECK` constraints (`NOT VALID`, so they
  are addable over existing rows) enforce the same bounds on every new write.
- **Defect found and fixed (D7):** interest state was loaded once, so switching
  subsidiary kept the previous business's "Interest recorded" badges. State is
  now keyed by business and ignored during render when the business changes,
  before the new fetch resolves.
- Idempotency: `unique (business_id, user_id, feature_key)` + `ON CONFLICT DO
  UPDATE` that keeps the existing note when the retry has none. Verified: two
  registrations produce one row and keep the note.
- Tenant derivation: business from the verified argument, `user_id` from
  `auth.uid()`, never from the client. Verified: non-member business → `42501`;
  reading a non-member business → 0 rows; a peer in the same business sees 0
  rows; a user with no staff row → `42501`.
- Grants: `SELECT` only for `authenticated`; `anon` has no table or function
  privilege; direct insert denied.
- **Overload ordering:** the migration drops the superseded 2-argument and
  0-argument signatures before creating the 3-argument and 1-argument ones.
  Verified by installing the old signatures first, applying the migration, and
  asserting `to_regprocedure` is null for the old ones and exactly one
  `register_feature_interest` candidate remains.
- **998 ordering (D6):** `998_create_all_missing_tables.sql` sorts after dated
  migrations and grants `INSERT/UPDATE/DELETE` on every table to
  `authenticated`. The 51-`z` closure re-asserts the contract. Verified in
  sequence: apply migration → simulate 998's grant → direct insert still fails
  (RLS has no INSERT policy) → re-run the closure → `SELECT` true,
  `INSERT/UPDATE/DELETE` false. The closure is also a no-op when applied before
  the feature migration.
- Signature changes are reflected in the regenerated contract manifest
  (deterministic on a second run).

### Executed matrix (fresh postgres:15)

| Scenario | Result |
|---|---|
| Owner registers against the active business | PASS |
| Repeat registration keeps the note, one row | PASS |
| Multi-business user registers against business B | PASS |
| Same user's view of business A is empty | PASS |
| Register against a non-member business | `42501` |
| Read a non-member business | 0 rows |
| Same-business peer reads the owner's interest | 0 rows |
| User with no staff row | `42501` |
| Blank / 121-char key / 1001-char note | `22023` |
| Direct insert | denied |
| Direct insert after simulated 998 grant | denied by RLS |
| Anon execute | denied |
| Closure applied before the migration | no-op |
| Migration applied twice | idempotent |

## 5. Public paths resolve to real files and the Worker allowlist

Verified by tests, not by inspection.

- Every `publicPath` in the catalogue must exist as a file, and
  `/features` must be in the Worker's static-marketing allowlist.
- Every `available` feature with a route must have that route registered in
  `App.tsx`; every unreleased feature must have no route. A capability cannot
  be advertised before it is reachable.
- The public page's cards must equal the released features with a `publicPath`.

## 6. Additional defect found in the review tooling (D8)

`scripts/check_schema_drift.py` matched only zero-argument RPC calls
(`.rpc('name')`), so parameterised calls (`.rpc('name', { ... })`) were
invisible. It reported 27 RPC references where the contract manifest records
264 — the gate was checking roughly 10% of the surface while reporting "0
drift". The regex now accepts arguments. After the fix it validates all 264
references (all backed). Negative control: a parameterised call to a
nonexistent RPC exits 1 with `[RPC] definitely_missing_rpc`.

This did not leave a production hole — the contract-manifest job already
compares all 264 — but the drift gate's own claim was misleading.

## 7. Defects found and fixed

| ID | Severity | Defect | Fix |
|---|---|---|---|
| D1 | High | Interest attributed to an arbitrary business for multi-business users | Explicit `p_business_id` + server membership check; client passes the active business |
| D2 | Medium | Public HTML enumerated 17 ecosystem capability names | Area-level prose only; leak test with negative control |
| D3 | Medium | Public card copy had already drifted from the catalogue; nothing enforced parity | Copy aligned; parity + card-set tests |
| D4 | Medium | "Empty module set" was treated as "unknown", hiding a real not-enabled state | `resolved` per business; page requires it |
| D5 | Low | Unbounded feature key and note | RPC validation + `CHECK` constraints |
| D6 | Medium | 998 blanket grant could restore table writes after the migration | Late closure; proven RLS denies even if grants return |
| D7 | Medium | Interest badges persisted across a business switch | State keyed by business, derived during render |
| D8 | Medium (tooling) | Drift gate saw only 27 of 264 RPC references | Regex accepts parameterised calls; negative-controlled |
| D9 | Medium | Five `related` references pointed at features the catalogue did not contain | Orders, Risk register, Campaigns and Notifications added as released entries; `sales-performance` corrected to `performance-intelligence` |
| D10 | Low | The `under_consideration` status was defined but no feature used it | The three Coming statuses now match the owner's illustrative mapping; a test fails if a status label becomes unused |
| D11 | Medium (tooling) | The detector had no regression test, and the contract workflow's path filter omitted it | `check_schema_drift_selftest.py` + CI step + path filters + local gate |
| D12 | High (accessibility) | The shared marketing footer rendered the copyright line at **2.4:1** (`#747d74` at 70% opacity on `#f2f5ef`) on all 38 public pages | Colour set to `#4e584f`, opacity removed (6.7:1); `marketingContrast.test.ts` pins the ratio and is negative-controlled |

## 8. Integration preparation (second pass)

Base commit: `ee853666ec98fde08273db0f83dad35f6829b227` (shallow clone, branch `main`).
Review branch: `feat/explore-avenize-directory` (local only; not pushed).

The second pass inspected every changed file against the base, re-ran the
migration matrix from an empty `postgres:15`, and added the detector's own
regression test. It found three further defects (D9–D11) and corrected the
catalogue from 74 to 78 entries (31 released, 5 coming, 42 ecosystem).

Evidence bundle: `docs/operations/evidence/2026-12-19-feature-directory/`
(base commit, file hashes, complete diff, command log).

## 9. Known limitations (deliberate, not defects)

1. Release-notification email and free-text suggestions are not built. Interest
   is recorded; the UI says "Interest recorded", not "we will email you".
2. The table accepts any bounded feature key. Validating keys against the
   catalogue in SQL would duplicate the catalogue into a second source of
   truth; the client only sends catalogue keys.
3. Public detail pages exist only for the eight released features with real
   content. The catalogue holds the rest; the tests require a real file before
   a path can be advertised.
4. The roadmap strings are present in the SPA bundle (client-rendered page).
   The app host is `noindex` and `/app` is disallowed; no public route renders
   them.
5. `p_business_id` defaults to the caller's earliest staff row when omitted.
   The client always sends the active business; the fallback keeps a
   single-business caller working without inventing a tenant.
6. Both RPCs use `set search_path = public`, matching repository convention.
   Every table and function reference inside them is schema-qualified, so the
   setting is not load-bearing.
7. The shell drift checker (`schema-drift-check.sh`) still matches only
   single-quoted RPC names. There are no double-quoted calls in `src/` today;
   the Python gate (which CI also runs) now covers all quoting styles.

## 10. Verification commands and results

```
npx tsc -b --force                     exit 0
npx vitest run                         1410 passed (148 files; 38 catalogue tests)
npm run build                          exit 0
npm run verify:cloudflare-build        49/49 checks
npm run verify:cloudflare-config       31/31 checks
python3 scripts/check_design_constitution.py   PASS (63 files, hex 590, slop 0)
python3 scripts/check_dead_ui.py               PASS
node scripts/check-accessible-button-names.mjs PASS
python3 scripts/check_schema_drift.py          OK 261 tables / 264 RPCs / 5 buckets
python3 scripts/check_schema_drift_selftest.py PASS (6 RPC call shapes)
axe (WCAG 2 A/AA), 1280/375/320      0 violations on /features, /features/crm, /pricing, /security, /
full chain on postgres:15            471/471 migrations, 0 failures
python3 scripts/generate_contract_manifest.py  1208 objects, deterministic
npm run lint                           exit 0 (warnings only, pre-existing)
npm run security:all                   exit 0
```

Live probe (read-only, no deployment):

```
https://avenize.com/features       404   (previous release; not deployed)
https://avenize.com/sitemap.xml    200   (8 feature detail pages, no directory yet)
https://avenize.com/robots.txt     200   (Disallow: /app)
https://app.avenize.com/app/features 200 (SPA shell, x-robots-tag: noindex, nofollow)
```

## 11. Owner actions before this is production-ready

1. Apply `20261219090000_feature_interest.sql` and the 51-`z` closure to the
   live database with `SUPABASE_DB_URL`.
2. Deploy the frontend so `avenize.com/features` and `/app/features` exist.
3. Re-run the interest matrix against the live database (the local matrix is
   not live evidence).
4. Verify the deployed page's canonical, robots, sitemap entry and rendered
   links with a real crawl.
5. Only then run the authenticated owner/member/restricted/business-switch
   session tests against production.
