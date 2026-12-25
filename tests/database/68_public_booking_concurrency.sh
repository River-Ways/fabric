#!/usr/bin/env bash
set -euo pipefail

PSQL=(psql -h "${PGHOST:-localhost}" -p "${PGPORT:-5432}" -U "${PGUSER:-postgres}" -d "${PGDATABASE:-test_avenize}" -v ON_ERROR_STOP=1)
BUSINESS_ID="ab500000-0000-0000-0000-000000000001"
ORG_ID="ab400000-0000-0000-0000-000000000001"
SERVICE_ID="ab600000-0000-0000-0000-000000000001"
A_REF="AVENIZE-CONCURRENCY-A"
B_REF="AVENIZE-CONCURRENCY-B"
A_LOG="/tmp/avenize-booking-a.log"
B_LOG="/tmp/avenize-booking-b.log"
A_PID=""

cleanup() {
  if [[ -n "${A_PID}" ]]; then
    wait "${A_PID}" 2>/dev/null || true
  fi
  "${PSQL[@]}" -qAt -c "
    DELETE FROM public.appointments WHERE booking_reference IN ('${A_REF}', '${B_REF}');
    DELETE FROM public.services WHERE id = '${SERVICE_ID}';
    DELETE FROM public.businesses WHERE id = '${BUSINESS_ID}';
    DELETE FROM public.organizations WHERE id = '${ORG_ID}';
  " >/dev/null 2>&1 || true
}
trap cleanup EXIT

"${PSQL[@]}" -qAt -c "
  DELETE FROM public.appointments WHERE booking_reference IN ('${A_REF}', '${B_REF}');
  DELETE FROM public.services WHERE id = '${SERVICE_ID}';
  DELETE FROM public.businesses WHERE id = '${BUSINESS_ID}';
  DELETE FROM public.organizations WHERE id = '${ORG_ID}';

  INSERT INTO public.organizations (id, name)
  VALUES ('${ORG_ID}', 'Appointment concurrency test org');

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('${BUSINESS_ID}', 'Appointment concurrency test business', '${ORG_ID}');

  INSERT INTO public.services (id, business_id, name, duration_minutes, is_active)
  VALUES ('${SERVICE_ID}', '${BUSINESS_ID}', 'Concurrency test service', 30, TRUE);
"

# Session A obtains the business advisory lock in its BEFORE INSERT trigger,
# inserts an uncommitted appointment, and deliberately holds the transaction.
"${PSQL[@]}" -qAt -c "
  BEGIN;
  INSERT INTO public.appointments
    (business_id, service_id, start_time, end_time, status, booking_reference)
  VALUES
    ('${BUSINESS_ID}', '${SERVICE_ID}', '2030-01-01 10:00:00+00',
     '2030-01-01 10:30:00+00', 'confirmed', '${A_REF}');
  SELECT pg_sleep(4);
  COMMIT;
" >"${A_LOG}" 2>&1 &
A_PID=$!

sleep 0.5
START_NS=$(date +%s%N)
set +e
"${PSQL[@]}" -qAt -c "
  INSERT INTO public.appointments
    (business_id, service_id, start_time, end_time, status, booking_reference)
  VALUES
    ('${BUSINESS_ID}', '${SERVICE_ID}', '2030-01-01 10:15:00+00',
     '2030-01-01 10:45:00+00', 'confirmed', '${B_REF}');
" >"${B_LOG}" 2>&1
B_STATUS=$?
set -e
END_NS=$(date +%s%N)
ELAPSED_MS=$(( (END_NS - START_NS) / 1000000 ))

wait "${A_PID}"
A_PID=""

if [[ ${B_STATUS} -eq 0 ]]; then
  echo "FAIL: concurrent overlapping appointment was accepted"
  cat "${B_LOG}"
  exit 1
fi
if ! grep -q "that time slot has just been taken" "${B_LOG}"; then
  echo "FAIL: second writer failed for an unexpected reason"
  cat "${B_LOG}"
  exit 1
fi
if [[ ${ELAPSED_MS} -lt 1000 ]]; then
  echo "FAIL: second writer did not wait on the transaction lock (elapsed ${ELAPSED_MS}ms)"
  cat "${B_LOG}"
  exit 1
fi

echo "PASS: concurrent overlapping appointment was serialized and rejected after ${ELAPSED_MS}ms"
