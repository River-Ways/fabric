#!/usr/bin/env bash
# Concurrency proof for the appraisal lifecycle.
#
# Question: can two corrections interleave and produce a history that is not a
# chain? Each correction reads the current rating, writes the new one and records
# {from, to}. If two sessions both read the same pre-state, the second records a
# false `from` and the ledger stops being trustworthy.
#
# The governed RPCs take SELECT ... FOR UPDATE on the review, so concurrent
# corrections must serialise. This script launches N corrections at the same time
# and asserts the result is one unbroken chain.
#
# Usage:
#   CONTAINER=pg-perf DB=avenize bash tests/database/48_performance_review_concurrency.sh
#   PGURL=postgresql://user:pass@host:5432/db bash tests/database/48_performance_review_concurrency.sh
#
# Exit 0 = chain intact. Exit 1 = interleaving detected. Exit 2 = fixture failed.

set -uo pipefail

CONTAINER="${CONTAINER:-}"
DOCKER_CMD="${DOCKER_CMD:-docker}"
DB="${DB:-avenize}"
N="${N:-8}"
BIZ='fb000000-0000-7000-8000-000000000002'
OWNER_STAFF='fb000000-0000-7000-8000-000000000020'
OWNER_USER='fb000000-0000-7000-8000-000000000010'
SUBJECT_STAFF='fb000000-0000-7000-8000-000000000021'
SUBJECT_USER='fb000000-0000-7000-8000-000000000011'
INITIAL_RATING=4

# A fresh review per run: a finalised review cannot be deleted (that is the guard
# this suite depends on), so the fixture must never need to remove one.
REVIEW="fb000000-0000-7000-8000-$(printf '%012d' $((RANDOM * RANDOM % 1000000000000)))"

sql() {
  if [ -n "${PGURL:-}" ]; then
    psql "$PGURL" -q -v ON_ERROR_STOP=1 "$@"
  else
    # DOCKER_CMD lets an environment that needs a privileged client
    # (e.g. "sudo -n docker") run the same script without editing it.
    $DOCKER_CMD exec -i "$CONTAINER" psql -U postgres -d "$DB" -q -v ON_ERROR_STOP=1 "$@"
  fi
}

seed() {
  sql <<SQL
BEGIN;
INSERT INTO public.organizations (id, name, owner_id)
VALUES ('fb000000-0000-7000-8000-000000000001', 'Concurrency Probe', '$OWNER_USER')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES ('$BIZ', 'Concurrency Co', 'fb000000-0000-7000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO auth.users (id, email) VALUES
  ('$OWNER_USER', 'c-owner@probe.test'),
  ('$SUBJECT_USER', 'c-subject@probe.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES ('$OWNER_STAFF', '$BIZ', '$OWNER_USER', 'O', 'O', 'c-owner@probe.test', 'owner', 'owner', true, true),
       ('$SUBJECT_STAFF', '$BIZ', '$SUBJECT_USER', 'S', 'S', 'c-subject@probe.test', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.performance_reviews
  (id, business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
VALUES ('$REVIEW', '$BIZ', '$SUBJECT_STAFF', '$SUBJECT_STAFF', '$OWNER_STAFF',
        'concurrency-probe-${REVIEW: -6}', 'completed', $INITIAL_RATING);
COMMIT;
SQL
}

correct_once() {
  local rating="$1"
  sql <<SQL
BEGIN;
SELECT set_config('request.jwt.claims',
  json_build_object('sub', '$OWNER_USER', 'role', 'authenticated')::text, true);
SET LOCAL ROLE authenticated;
SELECT public.correct_performance_review(
  '$REVIEW',
  'concurrent correction setting rating $rating',
  jsonb_build_object('rating_overall', $rating)
);
COMMIT;
SQL
}

echo "== seeding review $REVIEW =="
seed || { echo "SEED FAILED"; exit 2; }

echo "== launching $N concurrent corrections =="
pids=()
for i in $(seq 1 "$N"); do
  correct_once "$i" >/tmp/correction-$i.log 2>&1 &
  pids+=($!)
done
failures=0
for p in "${pids[@]}"; do
  wait "$p" || failures=$((failures + 1))
done

echo "== asserting =="
rows=$(sql -t -A -c "
SELECT coalesce(json_agg(json_build_object(
         'seq',  c.seq,
         'from', c.changes->'rating_overall'->>'from',
         'to',   c.changes->'rating_overall'->>'to') ORDER BY c.seq), '[]'::json)
  FROM public.performance_review_corrections c
 WHERE c.review_id = '$REVIEW';")
final=$(sql -t -A -c "SELECT rating_overall::text FROM public.performance_reviews WHERE id = '$REVIEW';")

echo "corrections recorded: $rows"
echo "final rating: $final"
echo "correction processes that failed: $failures"

# The invariant is a CHAIN, and the ledger has an explicit order (seq) precisely
# because created_at is the transaction start time and concurrent corrections can
# share it. Read the rows in that order and require each to start where the
# previous one ended.
verdict=$(python3 -c '
import json, sys
rows = sorted(json.loads(sys.argv[1]), key=lambda r: r["seq"])
final = float(sys.argv[2])
expected = int(sys.argv[3])
current = float(sys.argv[4])
breaks = []
for i, row in enumerate(rows):
    if float(row["from"]) != current:
        breaks.append({"seq": row["seq"], "expected_from": current, "recorded_from": float(row["from"])})
    current = float(row["to"])
print(json.dumps({
    "recorded": len(rows),
    "expected": expected,
    "breaks": breaks,
    "end": current,
    "final": final,
    "ok": len(rows) == expected and not breaks and current == final,
}))
' "$rows" "$final" "$N" "$INITIAL_RATING")

echo "chain walk: $verdict"
ok=$(printf '%s' "$verdict" | python3 -c "import json,sys; print(json.load(sys.stdin)['ok'])")

if [ "$ok" != "True" ]; then
  echo "FAIL: the correction history is not one chain — an interleaved correction recorded a false starting value"
  exit 1
fi

echo "PASS: $N concurrent corrections produced a consistent chain (each started where the previous ended)"
exit 0
