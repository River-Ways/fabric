#!/usr/bin/env bash
# Regression test for scripts/check_migration_replay_guards.py (issue #640).
#
# Builds disposable migration fixtures under a temp dir, copies the scanner in,
# and asserts its exit code for each shape. No database, no network, no repo
# mutation. Mirrors the fixture style of test_convergence_guards.sh.
#
# Exit 0 when every case matches the expected verdict, 1 otherwise.
set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCANNER="$REPO_ROOT/scripts/check_migration_replay_guards.py"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

# run_case <name> <expected_exit> <sql-file-content-var>
run_case() {
  local name="$1" expected="$2" body="$3"
  local dir="$TMP/$name"
  mkdir -p "$dir/scripts" "$dir/supabase/migrations"
  cp "$SCANNER" "$dir/scripts/check_migration_replay_guards.py"
  printf '%s\n' "$body" > "$dir/supabase/migrations/0001_fixture.sql"
  python3 "$dir/scripts/check_migration_replay_guards.py" >"$dir/out.txt" 2>&1
  local rc=$?
  if [ "$rc" -eq "$expected" ]; then
    echo "  PASS  $name (exit $rc)"
    pass=$((pass + 1))
  else
    echo "  FAIL  $name (expected exit $expected, got $rc)"
    sed 's/^/        /' "$dir/out.txt"
    fail=$((fail + 1))
  fi
}

echo "migration replay guard regression test"

# --- Case A: last definition is unguarded (the #640 failure) -> exit 1 --------
read -r -d '' CASE_A <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT 1 $$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT 2 $$;
SQL
run_case "last-def-unguarded" 1 "$CASE_A"

# --- Case B: every definition guarded by a helper -> exit 0 -------------------
read -r -d '' CASE_B <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$
  SELECT 1 WHERE public.is_business_member(p_business_id)
$$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  RETURN 2;
END $$;
SQL
run_case "all-helper-guarded" 0 "$CASE_B"

# --- Case C: inline staff + auth.uid() guard counts as guarded -> exit 0 ------
# This is the false-positive shape in #640 (current_metrics, country_market_analysis).
read -r -d '' CASE_C <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$
  SELECT 1 WHERE EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
  )
$$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.staff s
                 WHERE s.user_id = auth.uid() AND s.business_id = p_business_id)
  THEN RAISE EXCEPTION 'Not authorized for this business'; END IF;
  RETURN 2;
END $$;
SQL
run_case "inline-membership-guarded" 0 "$CASE_C"

# --- Case D: guard named only in a comment authorizes nothing -> exit 1 -------
read -r -d '' CASE_D <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT 1 $$;
-- TODO: call is_business_member(p_business_id) here
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  -- is_business_member(p_business_id)
  RETURN 2;
END $$;
SQL
run_case "comment-only-guard" 1 "$CASE_D"

# --- Case E: the #636 shape (unguarded sql + guarded closure) -> exit 1 -------
# The guarded closure form does not save the earlier unguarded form from replay.
read -r -d '' CASE_E <<'SQL' || true
CREATE OR REPLACE FUNCTION public.intelligence_capacity(p_business_id uuid)
RETURNS TABLE(x int) LANGUAGE sql SECURITY DEFINER AS $$ SELECT 1 $$;
CREATE OR REPLACE FUNCTION public.intelligence_capacity(p_business_id uuid)
RETURNS TABLE(x int) LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  PERFORM public.is_business_member(p_business_id);
  RETURN QUERY SELECT 1;
END $$;
SQL
run_case "636-replay-shape" 1 "$CASE_E"

# --- Case F: a single unguarded definition is out of scope -> exit 0 ----------
# check_rpc_authorization.py owns that shape; duplicating it here is noise.
read -r -d '' CASE_F <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT 1 $$;
SQL
run_case "single-definition-out-of-scope" 0 "$CASE_F"

# --- Case G: auth.uid() alone is an actor lookup, not a guard -> exit 1 -------
read -r -d '' CASE_G <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT auth.uid() $$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$ SELECT 2 $$;
SQL
run_case "auth-uid-alone-is-not-a-guard" 1 "$CASE_G"

# --- Case H: a non-correlated membership mention is not a guard -> exit 1 -----
# The fail-open shape: `public.staff` and `auth.uid()` appear in the body but no
# row of the relation is selected for this caller. Authorizes nothing.
read -r -d '' CASE_H <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$
  SELECT (SELECT count(*) FROM public.staff) + length(auth.uid()::text)
$$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$
  SELECT (SELECT count(*) FROM public.staff) + length(auth.uid()::text)
$$;
SQL
run_case "non-correlated-membership-mention" 1 "$CASE_H"

# --- Case I: actor bound to a variable, then correlated -> exit 0 -------------
read -r -d '' CASE_I <<'SQL' || true
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE v_user_id uuid := auth.uid();
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.staff s
                 WHERE s.user_id = v_user_id AND s.business_id = p_business_id)
  THEN RAISE EXCEPTION 'Not authorized for this business'; END IF;
  RETURN 1;
END $$;
CREATE OR REPLACE FUNCTION public.widget(p_business_id uuid)
RETURNS int LANGUAGE sql SECURITY DEFINER AS $$
  SELECT 2 WHERE EXISTS (SELECT 1 FROM public.staff s
                         WHERE s.user_id = auth.uid() AND s.business_id = p_business_id)
$$;
SQL
run_case "actor-variable-correlated" 0 "$CASE_I"

# --- Case J: the real tree must pass the ratchet -----------------------------
if python3 "$SCANNER" >"$TMP/real.txt" 2>&1; then
  echo "  PASS  real-tree-ratchet (exit 0)"
  pass=$((pass + 1))
else
  echo "  FAIL  real-tree-ratchet (expected exit 0)"
  sed 's/^/        /' "$TMP/real.txt"
  fail=$((fail + 1))
fi

echo "migration replay guard regression test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
