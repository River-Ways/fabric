# Feature Directory — integration evidence (2026-12-19)

Prepared for owner review. Nothing in this directory is deployed: no push, no
Cloudflare promotion, no production migration.

## Base and branch

- Repository: `akinsify00511-cpu/fabric` (shallow clone)
- Base commit: `ee853666ec98fde08273db0f83dad35f6829b227` (`main`)
- Review branch: `feat/explore-avenize-directory`
- Files changed: 26 (see `FEATURE_DIRECTORY.diff`, generated before the
  documentation commit and excluding this directory)

## Commits

- `32f1c1e feat(features): add the canonical feature catalogue`
- `b01e15f feat(features): persist tenant-scoped feature interest`
- `9a546d1 feat(features): add the Explore Avenize directory`
- `5ef5115 feat(marketing): publish the public features directory`
- `4eca738 test(features): lock catalogue parity and the public boundary`
- `e21ef6b fix(governance): make the drift detector see parameterised RPC calls`
- `87039e2 chore(contract): regenerate the manifest for the feature directory`

## Verification (run on this branch, in this container)

| Check | Command | Result |
| --- | --- | --- |
| Types | `npx tsc -b --force` | exit 0 |
| Unit tests | `npx vitest run` | 1420 passed / 150 files |
| Lint | `npm run lint` | exit 0 (warnings only, pre-existing) |
| Security audit | `npm run security:all` | exit 0 |
| Dead UI | `python3 scripts/check_dead_ui.py` | PASS (2 documented exceptions) |
| Design constitution | `python3 scripts/check_design_constitution.py` | PASS, 38 files improved |
| Accessible names | `node scripts/check-accessible-button-names.mjs` | PASS |
| Schema drift | `python3 scripts/check_schema_drift.py` | 261 tables / 264 RPCs / 5 buckets backed |
| Drift detector self-test | `python3 scripts/check_schema_drift_selftest.py` | PASS (6 call shapes) |
| Contract manifest | `python3 scripts/generate_contract_manifest.py` twice | byte-identical |
| Production build | `npm run build` | exit 0, 37/37 marketing shells normalized |
| Deploy artifact | `npm run verify:cloudflare-build` | 49/49 checks |
| Production config | `npm run verify:cloudflare-config` | 31/31 checks |
| Workflow YAML | `yaml.safe_load` on `ci.yml`, `schema-drift.yml` | valid |
| Public page, browser | Chromium at 1280/375/320 | 200, 11 cards, 0 console errors, 0 overflow |
| Directory render | `featuresDirectory.test.tsx` | 7 cases pass (layers, access, interest, search) |
| Public page, accessibility | axe `wcag2a`+`wcag2aa` at 1280/375/320 | 0 violations |
| Other public pages | axe on `/features/crm`, `/pricing`, `/security`, `/` | 0 violations |
| Full migration chain | 471 migrations on a fresh `postgres:15` | 471/471 applied, 0 failures |
| Chain privileges | after the full chain | `select=t insert=f update=f delete=f anon_exec=f auth_exec=t`, one policy, one overload |
| Chain functional | owner register, scoped read, non-member, direct write, anon | all as intended |

### Browser validation (built artifact)

Served `dist/` statically and driven with Chromium. `/features/` returns 200
with the expected title and H1, 11 in-page feature links, the shared navigation
(14 links) and footer, zero console errors and zero horizontal overflow at
1280, 375 and 320px.

The first run found one WCAG violation: the shared footer's copyright line at
**2.4:1**. That is a defect on all 38 public pages, not only this one. Fixed in
`public/discovery.css` (`#4e584f`, opacity removed → 6.7:1) and pinned by
`tests/frontend/lib/marketingContrast.test.ts`, which computes the ratio from
the stylesheet. Re-run: 0 violations on `/features/`, `/features/crm/`,
`/pricing/`, `/security/` and `/`.

### Full migration chain

`471` migrations applied in filename order against a fresh `postgres:15` with
`ON_ERROR_STOP=1`: **471 applied, 0 failures**. On that database the closure
holds after the blanket grant (`insert=false`, `anon_exec=false`, one policy,
one overload) and the functional checks pass, including a non-member business
and a direct write being refused.

### Drift detector negative control

Reverting the RPC pattern to the pre-fix form fails the self-test with
`got ['zero_arg']` (the parameterised, double-quoted, backticked and
multi-line calls disappear). Restoring the fix passes again. The control was
run in this session; the self-test is now a CI step.

### Database matrix (empty `postgres:15`, port 55434)

Sequence: `tests/database/ci_shim.sql` → `001_initial_schema.sql` →
superseded 2-arg/0-arg signatures → `20261219090000_feature_interest.sql`
(twice) → `zzzz…_feature_interest_privilege_closure.sql`.

- Overloads after the migration: `old_2arg=false old_0arg=false
  new_3arg=true new_1arg=true overloads=1` — the superseded signatures are
  removed, so no named call can be ambiguous.
- 13 assertions pass: owner registers against the active business; repeat is
  idempotent and keeps the note; business switching scopes correctly; a
  non-member business is rejected (42501) and returns nothing; a peer in the
  same business sees zero rows; a user with no staff row is rejected; blank
  and over-long keys and over-long notes are rejected; a direct insert is
  denied by the privilege contract; restoring the table grants still cannot
  write because there is no INSERT policy; anon is denied.
- Final state: `rows=2 select=true insert=false update=false delete=false
  anon_exec=false auth_exec=true`.
- Constraints: `feature_interest_key_len`, `feature_interest_note_len`,
  both `NOT VALID` (enforced on new writes, safe to add to a populated table).
- Applying the closure to a database that has not run the migration is a
  no-op (`PASS closure is a no-op before the migration`).

## Unresolved findings (recorded, not silently accepted)

1. **Live database not migrated.** `feature_interest` and both RPCs do not
   exist in production. `/features` is not deployed, so the marketing route
   still 404s live. Owner action: apply the migration chain with
   `SUPABASE_DB_URL`, then promote the Cloudflare build.
2. **No release-notification email or free-text suggestions.** Interest is
   stored and readable by the person who registered it; notifying them needs
   an email service and consent record that are out of this scope.
3. **The server accepts any bounded feature key.** Catalogue membership is
   not enforced in SQL, deliberately: a key the frontend no longer ships
   would otherwise become an error. The client only sends catalogue keys.
4. **`p_business_id` falls back to the caller's earliest staff row** when
   omitted. The client always supplies the active business; the fallback
   keeps a single-business caller working.
5. **Roadmap strings ship in the SPA bundle.** The signed-in page is
   client-rendered and the app host is `noindex` with `/app` disallowed; no
   public route renders the coming or ecosystem layers.
6. **Eight public detail pages.** Released features without a page are
   labelled "Listed in the directory" rather than linked to a missing page.
7. **The shell drift checker remains single-quote only.** No double-quoted
   RPC calls exist in `src/` today, and CI also runs the Python gate, which
   now covers every quoting style.
8. **GitHub Actions cannot produce evidence.** Every job in every workflow
   still fails before runner allocation (`runner=`, `steps=0`), the
   account-level condition recorded in `docs/operations/CI_RUNNER_OUTAGE.md`.
   The table above is local evidence, not CI evidence.

## Reproduction

```bash
git checkout feat/explore-avenize-directory
npm ci
npx tsc -b --force && npx vitest run
python3 scripts/check_schema_drift_selftest.py
python3 scripts/check_schema_drift.py
VITE_SUPABASE_URL=https://abcdefghijklmnopq.supabase.co \
VITE_SUPABASE_ANON_KEY=sb_publishable_abcdefghijklmnop npm run build
npm run verify:cloudflare-build && npm run verify:cloudflare-config
```

Database matrix: start `postgres:15`, apply `ci_shim.sql`,
`001_initial_schema.sql` and the superseded signatures, then the migration
twice and the closure. The 13 assertions and the expected privilege state are
listed above.

## Review response (2026-12-19)

- D13 multi-business attribution fixed; `tests/database/45_feature_interest_authorization.sql`
  (11 assertions, negative-controlled).
- D14: Reports and Automations were `available` while the module gate refused
  them; moved to Coming. Public `/features/automations` page and its references
  removed.
- Catalogue claims validator: 29 available, 0 failures, 0 gated.
- 1424 unit tests (151 files), tsc 0, chain 471/471, axe 0 violations,
  artifact 48/48 (37 marketing routes).
- Packet: `docs/operations/reviews/FEATURE_DIRECTORY_CATALOGUE_REVIEW_PACKET.md`.
