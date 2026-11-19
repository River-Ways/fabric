# Account deletion processor security

## Authentication boundary

The account deletion processor is a scheduled, server-to-server endpoint. It must not accept a customer access token or the Supabase service-role key as its HTTP credential.

The scheduled job reads the dedicated secret named `account_deletion_cron_secret` from Supabase Vault and sends it as a bearer credential. The Edge Function reads the matching value from the `ACCOUNT_DELETION_CRON_SECRET` Edge Function secret.

These two values must match. Store the same high-entropy random value in both locations. Do not store it in source control, application code, browser configuration, logs, or a URL.

The function uses the service-role key only for its internal database and Auth operations after it validates the dedicated cron credential. It fails closed with HTTP 503 when required configuration is absent and HTTP 401 when the credential is invalid.

## Required setup

1. Generate a unique high-entropy secret for this processor.
2. Store it in Supabase Vault as `account_deletion_cron_secret`.
3. Set the Supabase Edge Function secret `ACCOUNT_DELETION_CRON_SECRET` to the same value.
4. Keep `SUPABASE_SERVICE_ROLE_KEY` in the Edge Function secret store. Do not use it as the scheduled HTTP credential.
5. Confirm the scheduled job sends `Authorization: Bearer <Vault secret>`.
6. Test the endpoint in an isolated project: no credential returns 401, a wrong credential returns 401, the dedicated secret reaches the processor, and missing configuration returns 503.
7. Confirm that the deletion queue still enforces its retention period, legal holds, owner protection, and service-role-only RPC grants.

## Operational limits

This change updates repository code only. It does not set or rotate Supabase secrets, change the live Vault, run a migration, or change the live cron job.

The scheduler and Edge Function must be configured with the same dedicated secret before the processor can run. Verify that configuration in a safe test project before production rollout.
