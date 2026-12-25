#!/usr/bin/env bash
# Full logical backup/restore rehearsal for the synthetic PostgreSQL 17 CI DB.
# This proves the dump/restore path without exporting production customer data.
set -euo pipefail

: "${PGUSER:=postgres}"
: "${PGPASSWORD:?PGPASSWORD is required}"
: "${PGDATABASE:=test_avenize}"
: "${RESTORE_DB:=avenize_restore_verify}"
: "${BACKUP_DIR:=${RUNNER_TEMP:-/tmp}}"

DUMP_FILE="${BACKUP_DIR}/avenize-ci-restore.dump"
IMAGE="postgres:17"

# Add a known row so this proves data restoration, not only schema recreation.
docker run --rm --network host -e PGPASSWORD="$PGPASSWORD" "$IMAGE" psql \
  --host=127.0.0.1 --username="$PGUSER" --dbname="$PGDATABASE" \
  --set=ON_ERROR_STOP=1 \
  --command="DROP TABLE IF EXISTS public.ci_restore_probe" \
  --command="CREATE TABLE public.ci_restore_probe (id integer PRIMARY KEY, payload text NOT NULL)" \
  --command="INSERT INTO public.ci_restore_probe (id, payload) VALUES (1, 'avenize-postgres17-restore-ok')"

docker run --rm --network host \
  -e PGPASSWORD="$PGPASSWORD" \
  -v "$BACKUP_DIR:/backup" \
  "$IMAGE" pg_dump \
    --host=127.0.0.1 --username="$PGUSER" --dbname="$PGDATABASE" \
    --format=custom --no-owner --file=/backup/avenize-ci-restore.dump

test -s "$DUMP_FILE"
sha256sum "$DUMP_FILE" > "$DUMP_FILE.sha256"
sha256sum --check "$DUMP_FILE.sha256"
docker run --rm --network host -v "$BACKUP_DIR:/backup" "$IMAGE" \
  pg_restore --list /backup/avenize-ci-restore.dump >/dev/null

docker run --rm --network host -e PGPASSWORD="$PGPASSWORD" "$IMAGE" psql \
  --host=127.0.0.1 --username="$PGUSER" --dbname=postgres \
  --set=ON_ERROR_STOP=1 \
  --command="DROP DATABASE IF EXISTS $RESTORE_DB WITH (FORCE)" \
  --command="CREATE DATABASE $RESTORE_DB"

docker run --rm --network host \
  -e PGPASSWORD="$PGPASSWORD" \
  -v "$BACKUP_DIR:/backup" \
  "$IMAGE" pg_restore \
    --host=127.0.0.1 --username="$PGUSER" --dbname="$RESTORE_DB" \
    --no-owner --exit-on-error /backup/avenize-ci-restore.dump

query() {
  local database="$1"
  local sql="$2"
  docker run --rm --network host -e PGPASSWORD="$PGPASSWORD" "$IMAGE" psql \
    --host=127.0.0.1 --username="$PGUSER" --dbname="$database" \
    --tuples-only --no-align --set=ON_ERROR_STOP=1 --command="$sql"
}

for check in \
  "SELECT count(*) FROM supabase_migrations.schema_migrations" \
  "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('r','p')" \
  "SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prokind='f'" \
  "SELECT count(*) FROM pg_policies"; do
  source_value="$(query "$PGDATABASE" "$check")"
  restored_value="$(query "$RESTORE_DB" "$check")"
  if [[ "$source_value" != "$restored_value" ]]; then
    echo "RESTORE MISMATCH: $check source=$source_value restored=$restored_value" >&2
    exit 1
  fi
  echo "RESTORE CHECK PASS: $check = $source_value"
done

acl_check="SELECT (NOT has_function_privilege('authenticated','public.approve_time_off(uuid)','EXECUTE')) AND has_function_privilege('service_role','public.approve_time_off(uuid)','EXECUTE') AND has_function_privilege('anon','public.accept_portal_invitation(text)','EXECUTE')"
source_acl="$(query "$PGDATABASE" "$acl_check")"
restored_acl="$(query "$RESTORE_DB" "$acl_check")"
if [[ "$source_acl" != "t" || "$restored_acl" != "t" ]]; then
  echo "RESTORE ACL CHECK FAIL: source=$source_acl restored=$restored_acl" >&2
  exit 1
fi

probe="$(query "$RESTORE_DB" "SELECT payload FROM public.ci_restore_probe WHERE id = 1")"
if [[ "$probe" != "avenize-postgres17-restore-ok" ]]; then
  echo "RESTORE DATA CHECK FAIL: payload=$probe" >&2
  exit 1
fi
echo "RESTORE DATA CHECK PASS: known probe row restored"

docker run --rm --network host -e PGPASSWORD="$PGPASSWORD" "$IMAGE" psql \
  --host=127.0.0.1 --username="$PGUSER" --dbname="$PGDATABASE" \
  --set=ON_ERROR_STOP=1 --command="DROP TABLE public.ci_restore_probe"

docker run --rm --network host -e PGPASSWORD="$PGPASSWORD" "$IMAGE" psql \
  --host=127.0.0.1 --username="$PGUSER" --dbname=postgres \
  --set=ON_ERROR_STOP=1 --command="DROP DATABASE $RESTORE_DB WITH (FORCE)"

rm -f "$DUMP_FILE" "$DUMP_FILE.sha256"
echo "CI_BACKUP_RESTORE_PASS: PostgreSQL 17 logical dump, checksum, restore, schema/data metadata and critical ACLs verified."
