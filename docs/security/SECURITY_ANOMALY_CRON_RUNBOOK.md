# Security Anomaly Scanner — Live Scheduling

The scanner is `supabase/functions/security-anomaly-scan`.

## Required Supabase Vault secrets

Set these in the Supabase project Vault; never commit their values:

- `project_url` — the project HTTPS URL.
- `publishable_key` — the project publishable/anon key.
- `security_anomaly_cron_secret` — a randomly generated high-entropy value.

The Edge Function reads `SECURITY_ANOMALY_CRON_SECRET` from its function secrets. The cron job reads the same value from Vault.

## Cron job

Schedule the function every 5 minutes using Supabase Cron. The request must include:

- `Content-Type: application/json`
- `apikey: <publishable_key from Vault>`
- `x-anomaly-cron-secret: <security_anomaly_cron_secret from Vault>`

The request target is `/functions/v1/security-anomaly-scan` on the project URL.

## Verification

After deployment and scheduling:

1. Confirm the Edge Function returns a JSON result containing `scanned`, `anomaly_candidates`, and `alerts_emitted`.
2. Confirm Supabase Cron history shows successful executions.
3. Generate a controlled test burst in a non-production test business and confirm `security_anomaly_detected` appears in `audit_logs` with `automated: true` in `new_values`.
4. Confirm repeated scans do not create duplicate alerts inside the one-hour deduplication window.

Production remains `VERIFY-LIVE` until the schedule, secrets, successful run history, and controlled detection evidence are captured.
