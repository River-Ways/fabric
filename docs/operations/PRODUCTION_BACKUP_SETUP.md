# Avenize production database backup setup

## Current constraint

The connected Supabase organization is on the Free plan. Supabase's current
backup documentation provides scheduled daily backups for Pro, Team and
Enterprise projects; Free projects must export their own logical backups and
store them off-site. Point-in-Time Recovery is a paid add-on and is not enabled.

The repository already contains a production convergence runbook, but the
execution environment does not have a configured `SUPABASE_DB_URL`. No
production dump has been taken in this session.

## Backup design

The manual workflow `.github/workflows/supabase-backup.yml` is intentionally
gated by an explicit `confirm_production_backup` input. It:

1. Uses a PostgreSQL 17 client against the production connection URL.
2. Creates a custom-format logical dump with owner/ACL handling documented.
3. Encrypts the dump with age using a public recipient key.
4. Uploads the encrypted dump, checksum and manifest to a private Cloudflare R2
   bucket.
5. Downloads the encrypted object and byte-compares it with the upload.

The age private key must be kept offline (or in a separately controlled recovery
system); the GitHub workflow only needs the public recipient key. Never commit
database URLs, R2 credentials or age private keys.

## Required protected GitHub secrets

- `SUPABASE_DB_URL` — production PostgreSQL connection URL.
- `R2_ENDPOINT` — `https://<account-id>.r2.cloudflarestorage.com`.
- `R2_BUCKET` — private bucket name.
- `R2_ACCESS_KEY_ID` and `R2_SECRET_ACCESS_KEY` — scoped R2 credentials.
- `AGE_RECIPIENT` — age public recipient key; retain the matching private key
  offline and test recovery access.

The bucket must be private, with a lifecycle policy (suggested initial retention:
30 daily backups), no public access, and access limited to the backup identity.
R2 is usage-based; verify the current free allowance and set an account budget/
alert before enabling a schedule. No bucket or paid resource is created by this
repository change.

## Activation and restore acceptance

Do not add a recurring schedule until all required secrets exist, the private
bucket and lifecycle policy are verified, and the first encrypted backup has
been uploaded and independently downloaded.

A production restore must be rehearsed into a separate non-production project
or isolated PostgreSQL 17 target. Verify schema, row counts, RLS, function
grants, storage-object recovery, auth configuration, Edge Function secrets,
and application smoke tests. A successful CI synthetic restore is not proof
that a production backup is restorable.

The CI workflow also runs `scripts/backup/verify-ci-restore.sh` against its
synthetic PostgreSQL 17 database. This tests the pg_dump/pg_restore mechanism,
including a known data row and critical function ACLs, without exporting
customer data.
