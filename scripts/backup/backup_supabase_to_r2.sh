#!/usr/bin/env bash
# Encrypted, off-site logical backup of the production Supabase database to a
# private Cloudflare R2 bucket. Requires explicit workflow_dispatch approval.
set -euo pipefail
umask 077

: "${SUPABASE_DB_URL:?SUPABASE_DB_URL secret is required}"
: "${R2_ENDPOINT:?R2_ENDPOINT is required}"
: "${R2_BUCKET:?R2_BUCKET is required}"
: "${AWS_ACCESS_KEY_ID:?R2 access key is required}"
: "${AWS_SECRET_ACCESS_KEY:?R2 secret key is required}"
: "${AGE_RECIPIENT:?AGE_RECIPIENT public key is required}"

BACKUP_DIR="${RUNNER_TEMP:-/tmp}/avenize-production-backup"
mkdir -p "$BACKUP_DIR"
trap 'rm -rf "$BACKUP_DIR"' EXIT

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
KEY="avenize/production/postgres17/avenize-$STAMP.dump.age"
DUMP="$BACKUP_DIR/avenize.dump"
ENCRYPTED="$BACKUP_DIR/avenize.dump.age"

# Use the same PostgreSQL major as production. The connection URL is passed as
# an environment variable; it is never printed or written to the repository.
docker run --rm -e SUPABASE_DB_URL \
  -v "$BACKUP_DIR:/backup" postgres:17 \
  sh -ceu 'pg_dump --format=custom --no-owner --no-acl "$SUPABASE_DB_URL" > /backup/avenize.dump'

test -s "$DUMP"
sha256sum "$DUMP" > "$DUMP.sha256"
age --encrypt --recipient "$AGE_RECIPIENT" --output "$ENCRYPTED" "$DUMP"
sha256sum "$ENCRYPTED" > "$ENCRYPTED.sha256"

cat > "$BACKUP_DIR/manifest.json" <<EOF
{
  "project_ref": "kgsgqvatyleetyquffya",
  "database_major": 17,
  "created_at_utc": "$STAMP",
  "format": "pg_dump custom",
  "encryption": "age public-key encryption",
  "age_recipient": "$AGE_RECIPIENT",
  "plaintext_sha256": "$(cut -d' ' -f1 "$DUMP.sha256")",
  "encrypted_sha256": "$(cut -d' ' -f1 "$ENCRYPTED.sha256")",
  "encrypted_bytes": "$(wc -c < "$ENCRYPTED" | tr -d ' ')",
  "restore_test": "CI synthetic PostgreSQL 17 round-trip; production restore must be rehearsed separately"
}
EOF

export AWS_DEFAULT_REGION=auto
aws s3 cp "$ENCRYPTED" "s3://$R2_BUCKET/$KEY" --endpoint-url "$R2_ENDPOINT" --only-show-errors
aws s3 cp "$ENCRYPTED.sha256" "s3://$R2_BUCKET/$KEY.sha256" --endpoint-url "$R2_ENDPOINT" --only-show-errors
aws s3 cp "$BACKUP_DIR/manifest.json" "s3://$R2_BUCKET/$KEY.manifest.json" --endpoint-url "$R2_ENDPOINT" --only-show-errors

# Verify the uploaded encrypted object and metadata by downloading it again.
aws s3 cp "s3://$R2_BUCKET/$KEY" "$BACKUP_DIR/roundtrip.dump.age" --endpoint-url "$R2_ENDPOINT" --only-show-errors
cmp "$ENCRYPTED" "$BACKUP_DIR/roundtrip.dump.age"
aws s3api head-object --bucket "$R2_BUCKET" --key "$KEY" --endpoint-url "$R2_ENDPOINT" >/dev/null

echo "PRODUCTION_BACKUP_UPLOAD_PASS: encrypted PostgreSQL 17 dump uploaded and byte-verified at s3://$R2_BUCKET/$KEY"
