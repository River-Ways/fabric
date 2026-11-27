#!/usr/bin/env bash
# test_migration_policy_replay_guards.sh — prove the replay guard FAILS CLOSED.
#
# Issue #645: on migration replay, 074_critical_rls_fix.sql aborted before its
# user_xp lockdown and 041_business_insert_policy.sql re-created a world-open
# `FOR ALL USING (true)` policy, leaving public.user_xp readable by anon.
#
# Each case builds a throwaway copy of supabase/migrations, optionally reverting
# exactly the fix hunks, and asserts the checker's exit code and message. No
# database, no network, no mutation of the real tree.
#
# Usage: bash scripts/test_migration_policy_replay_guards.sh
set -u
cd "$(dirname "$0")/.."
ROOT=$PWD
CHECKER="$ROOT/scripts/check_migration_policy_replay_guards.py"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fixture() { # fixture <name> -> path with a pristine copy of the migration chain
  local dir="$TMP/$1"
  mkdir -p "$dir/supabase/migrations"
  cp supabase/migrations/*.sql "$dir/supabase/migrations/"
  printf '%s' "$dir"
}

run() { # run <fixture-dir> ; sets OUT and RC
  OUT=$(python3 "$CHECKER" --root "$1" 2>&1); RC=$?
}

# expect <label> <expected-rc> <expected-substring>
expect() {
  if [ "$RC" != "$2" ]; then
    bad "$1 (expected exit $2, got $RC)"
    printf '%s\n' "$OUT" | sed 's/^/       /'
  elif ! printf '%s' "$OUT" | grep -qF "$3"; then
    bad "$1 (missing message: $3)"
    printf '%s\n' "$OUT" | sed 's/^/       /'
  else
    ok "$1 (exit $RC: $3)"
  fi
}

echo "-- fixed tree --"
run "$ROOT"
expect "user_xp stays tenant-scoped on the fixed chain" 0 "stays tenant-scoped"

echo "-- negative controls: revert the fix hunks --"
NEG=$(fixture neg)
python3 - "$NEG" <<'PY' || exit 1
import pathlib, sys
root = pathlib.Path(sys.argv[1])

m41 = root / "supabase/migrations/041_business_insert_policy.sql"
s = m41.read_text()
before = s
s = s.replace("-- Keep user_xp protected throughout migration replay; never disable its RLS.",
              "ALTER TABLE user_xp DISABLE ROW LEVEL SECURITY;")
s = s.replace("""REVOKE ALL ON user_xp FROM PUBLIC, anon;
GRANT ALL ON user_xp TO postgres, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON user_xp TO authenticated;""",
              "GRANT ALL ON user_xp TO postgres, anon, authenticated, service_role;")
start = s.index("-- Tenant-safe user_xp policies.")
end = s.index("CREATE POLICY user_xp_own_delete ON user_xp FOR DELETE TO authenticated USING (user_id = auth.uid());") + len(
    "CREATE POLICY user_xp_own_delete ON user_xp FOR DELETE TO authenticated USING (user_id = auth.uid());")
s = s[:start] + 'CREATE POLICY "Allow all on user_xp" ON user_xp FOR ALL USING (true) WITH CHECK (true);' + s[end:]
assert s != before, "041 revert applied nothing"
m41.write_text(s)

m74 = root / "supabase/migrations/074_critical_rls_fix.sql"
s = m74.read_text()
before = s
s = s.replace('DROP POLICY IF EXISTS "businesses_own_select" ON businesses;\n', "", 1)
assert s != before, "074 revert applied nothing"
m74.write_text(s)
PY
run "$NEG"
expect "pre-fix 041/074 reopens user_xp on replay" 1 'world-open policy "allow all on user_xp"'
printf '%s' "$OUT" | grep -qF "role anon still holds" && ok "pre-fix replay grants anon on user_xp (detected)" \
  || bad "pre-fix replay grants anon on user_xp (not detected)"

echo "-- negative controls: each assertion is live --"
RLS=$(fixture rls)
printf 'ALTER TABLE user_xp DISABLE ROW LEVEL SECURITY;\n' > "$RLS/supabase/migrations/999_negative_rls.sql"
run "$RLS"
expect "a later RLS disable is caught" 1 "RLS is not enabled on public.user_xp"

GRANT=$(fixture grant)
printf 'GRANT ALL ON user_xp TO anon;\n' > "$GRANT/supabase/migrations/999_negative_grant.sql"
run "$GRANT"
expect "a later anon grant is caught" 1 "role anon still holds"

OPEN=$(fixture open)
printf 'CREATE POLICY "reopened" ON user_xp FOR ALL USING (true) WITH CHECK (true);\n' \
  > "$OPEN/supabase/migrations/999_negative_policy.sql"
run "$OPEN"
expect "a later world-open policy is caught" 1 'world-open policy "reopened"'

echo
printf 'passed %d, failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
