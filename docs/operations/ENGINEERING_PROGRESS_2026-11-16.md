# Avenize engineering progress — 2026-11-16

## Working branch

- Branch: `fix/migration-rehearsal-atomic-mainline-20261116`
- Base: `main` at `ac47415d0a2173cb35f27fc6c0da735d28c5ee85`
- Implementation commit: `221bbd715c83adbda831e7838d389be9b5828dc4`
- Implementation tree: `d6f37aa4064e497e22bc825209232f31f206aee0`
- Changed file: `scripts/check_migration_apply.py`

## Change

1. Each migration file is invoked by `psql --single-transaction -v ON_ERROR_STOP=1`, so a failed file cannot leave earlier statements from that same file committed while the rehearsal records the file as failed.
2. The freshness guard now checks non-extension public relations, routines and user-defined types, rather than only the historical `businesses` and `staff` sentinel tables.
3. The opt-in `--selftest` exercises per-file command isolation/order, transaction flag presence, precise failure reporting, freshness-query catalog coverage, rejection of existing application objects, and rejection of an unavailable database.

## Verification performed in this execution

- `python3 -m py_compile /tmp/check_migration_apply.py`: PASS on a local reconstruction of the committed implementation.
- `python3 /tmp/check_migration_apply.py --selftest`: PASS on that reconstructed mock harness.
- The mock harness did not connect to PostgreSQL and did not execute any migration.
- This execution environment has no `psql`, `docker`, `cargo` or `rustc`; no PostgreSQL 15/17 replay, Rust build, native binding generation or device build is claimed.

## Certification boundary

This improves rehearsal atomicity and rejects more partially initialized fixtures. It does **not** make the 466-migration chain idempotent and does not claim to repair the reported 92/466 replay failures or grant-surface drift. No historical baseline was edited. The original WP3 87-entry baseline and the later WS-1-D6 22-failure result remain separate records.

## Next required verification

Run the committed script on disposable PostgreSQL 15 and 17 databases, first confirming the public-object preflight accepts a genuinely clean Supabase-compatible fixture and rejects fixtures containing only a routine or user-defined type. Then verify transaction compatibility across all 466 migration files and remeasure fresh apply, replay and grants independently. Production remains frozen; no production migration is authorized by this branch.
