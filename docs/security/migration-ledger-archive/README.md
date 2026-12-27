# Live migration ledger archive — archival only

**ARCHIVAL ONLY — NOT RUNNABLE**

This directory preserves exact SQL payloads recovered from the connected Supabase migration ledger. Each file is named with its applied ledger version and logical migration name. The first lines are an archival-only header; the original SQL payload begins immediately after:

`-- Do not move into supabase/migrations or replay against any database.`

## Safety rules

- Never move these files into `supabase/migrations/`.
- Never execute these files against staging or production.
- Never use these files as a replacement for an ordered migration plan.
- They are forensic source-history evidence only.
- The archive does not claim that every live object is currently correct or that a clean install reproduces production.

## Verification

There are currently **127 archived payloads**. Each was independently compared with its matching live ledger row using Git blob SHA-1 after removing the archival-only header; **127/127 matched exactly**.

The archive is focused on P0/P1 tenant, RLS, RPC, payment, invoice, subscription, staff, signature, internal-table and red-team hardening migrations. Other ledger rows remain under reconciliation.

To reproduce the full migration reconciliation after exporting the read-only ledger query in `supabase/security/zero_cost_live_rpc_audit.sql` as JSON:

```bash
python3 scripts/reconcile_supabase_migrations.py \
  --ledger-json /path/to/live-ledger-export.json \
  --migrations-dir supabase/migrations \
  --archive-dir docs/security/migration-ledger-archive
```

The reconciliation tool distinguishes runnable migration files from archived payloads. Filename or logical-name similarity is never treated as proof of application; exact content hashes are the primary identity check.
