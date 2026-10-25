-- Production-only trigger behavior probe.
--
-- WHY THIS EXISTS
-- A catalog comparison can show that production has a trigger the candidate does
-- not, but it cannot say whether removing it changes behavior. The owner asked for
-- an explicit preservation/replacement/retirement decision on two production-only
-- triggers, and that decision needs measured effects, not names.
--
-- This script measures the effect of each trigger by doing the thing the trigger
-- watches and counting the rows that appear. Every probe runs inside a
-- transaction that is rolled back, so it is read-only in effect and safe against
-- a database you must not modify.
--
-- USAGE
--   psql "$DATABASE_URL" -f scripts/probe_production_only_trigger_behavior.sql
--
-- EXPECTED RESULTS
--   Production shape: probe 1 seeds 1/1/1, probe 2 posts 1 journal entry.
--   Candidate:        probe 1 seeds 0/0/0, probe 2 posts 0 journal entries.
-- The difference is the finding. This script never raises: it reports, so it can
-- be run against either side and compared.

\set ON_ERROR_STOP off

\echo '=== Probe 1: does creating a business seed its defaults? ==='
\echo '    Watches production-only trigger on_business_created_defaults'
\echo '    (handle_new_business_defaults: business_entitlements, business_branding,'
\echo '     tax_configurations). Expected production 1/1/1, candidate 0/0/0.'
BEGIN;
INSERT INTO public.businesses (id, name)
VALUES ('aaaaaaaa-0000-4000-8000-000000000001', 'trigger-probe')
ON CONFLICT DO NOTHING;
SELECT
  (SELECT count(*) FROM public.business_entitlements
     WHERE business_id = 'aaaaaaaa-0000-4000-8000-000000000001') AS entitlements,
  (SELECT count(*) FROM public.business_branding
     WHERE business_id = 'aaaaaaaa-0000-4000-8000-000000000001') AS branding,
  (SELECT count(*) FROM public.tax_configurations
     WHERE business_id = 'aaaaaaaa-0000-4000-8000-000000000001') AS tax_configs;
ROLLBACK;

\echo ''
\echo '=== Probe 2: does sending an invoice post a journal entry? ==='
\echo '    Watches production-only trigger post_invoice_to_ledger.'
\echo '    Expected production 1, candidate 0.'
BEGIN;
-- A staff row and a matching auth.users row are needed so the audit trigger and
-- the access assertion both succeed; without them the probe would fail for
-- reasons unrelated to the trigger under test.
INSERT INTO public.businesses (id, name)
VALUES ('aaaaaaaa-0000-4000-8000-000000000002', 'ledger-probe')
ON CONFLICT DO NOTHING;
INSERT INTO auth.users (id, email)
VALUES ('bbbbbbbb-0000-4000-8000-000000000002', 'ledger-probe@example.invalid')
ON CONFLICT DO NOTHING;
INSERT INTO public.staff (id, business_id, user_id, name, email, role, is_active)
VALUES ('cccccccc-0000-4000-8000-000000000002',
        'aaaaaaaa-0000-4000-8000-000000000002',
        'bbbbbbbb-0000-4000-8000-000000000002',
        'Ledger Probe', 'ledger-probe@example.invalid', 'owner', true)
ON CONFLICT DO NOTHING;
SET LOCAL request.jwt.claims =
  '{"sub":"bbbbbbbb-0000-4000-8000-000000000002","role":"authenticated"}';
INSERT INTO public.invoices
  (id, business_id, invoice_number, client_name, total, subtotal, status, currency, issue_date)
VALUES ('dddddddd-0000-4000-8000-000000000002',
        'aaaaaaaa-0000-4000-8000-000000000002',
        'LEDGER-PROBE-1', 'Probe Client', 1000, 1000, 'draft', 'NGN', current_date)
ON CONFLICT DO NOTHING;
-- The trigger fires on the transition into 'sent', so the update is the event.
UPDATE public.invoices SET status = 'sent'
WHERE id = 'dddddddd-0000-4000-8000-000000000002';
SELECT
  (SELECT count(*) FROM public.journal_entries
     WHERE business_id = 'aaaaaaaa-0000-4000-8000-000000000002') AS journal_entries,
  (SELECT count(*) FROM public.accounts
     WHERE business_id = 'aaaaaaaa-0000-4000-8000-000000000002') AS default_accounts;
ROLLBACK;

\echo ''
\echo '=== Trigger inventory on the two tables ==='
SELECT c.relname AS table_name, t.tgname AS trigger_name, p.proname AS function_name
FROM pg_trigger t
JOIN pg_class c ON c.oid = t.tgrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_proc p ON p.oid = t.tgfoid
WHERE n.nspname = 'public'
  AND NOT t.tgisinternal
  AND c.relname IN ('businesses', 'invoices')
  AND (t.tgname IN ('on_business_created_defaults', 'post_invoice_to_ledger')
       OR p.proname IN ('handle_new_business_defaults', 'post_invoice_to_ledger',
                        'avenize_post_invoice_to_ledger'))
ORDER BY c.relname, t.tgname;

\echo ''
\echo '=== Is the candidate ledger function reachable at all? ==='
\echo '    A function with no trigger and no caller never runs.'
SELECT p.proname AS function_name,
       pg_get_function_arguments(p.oid) AS arguments,
       pg_get_function_result(p.oid) AS returns,
       (SELECT count(*) FROM pg_trigger t WHERE t.tgfoid = p.oid) AS trigger_attachments
FROM pg_proc p
WHERE p.pronamespace = 'public'::regnamespace
  AND p.proname IN ('avenize_post_invoice_to_ledger', 'post_invoice_to_ledger');
