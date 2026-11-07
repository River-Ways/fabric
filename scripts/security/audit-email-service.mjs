#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/email-service/index.ts', 'utf8')
const migration = readFileSync('supabase/migrations/20261010100000_email_events_processing_claim.sql', 'utf8')
const recoverySchedule = readFileSync('supabase/migrations/20261011140000_email_service_recovery_schedule.sql', 'utf8')
const cronAuthMigration = readFileSync('supabase/migrations/20261107090000_email_service_cron_vault_verifier.sql', 'utf8')
const webhook = readFileSync('supabase/functions/resend-webhook/index.ts', 'utf8')
const failures = []

if (!/update\(\{ status: 'processing', error: null \}\)[\s\S]*?\.eq\('id', eventId\)[\s\S]*?\.eq\('status', 'queued'\)[\s\S]*?\.select\('id'\)[\s\S]*?\.maybeSingle\(\)/.test(source)) failures.push('email-service must atomically claim only queued events before provider delivery')
if (!/if \(!claimed\)[\s\S]*?return \{ id: eventId, status: currentRows\?\.\[0\]\?\.status \|\| 'missing' \}/.test(source)) failures.push('losing concurrent senders must return current event state without sending')
if (!/'Idempotency-Key': event\.id/.test(source)) failures.push('provider request must use the stable event ID as its idempotency key')
if (!/\.eq\('id', eventId\)\.eq\('status', 'processing'\)/.test(source)) failures.push('terminal event transitions must be conditional on the event still being processing')
if (!/status IN \('queued','processing','sent','delivered','opened','bounced','complained','failed','cancelled'\)/.test(migration)) failures.push('database constraint must permit the processing claim state')
if (!/status IN \('pending','queued','sent','delivered','opened','clicked','bounced','unsubscribed','spam','failed'\)/.test(migration)) failures.push('campaign send ledger must permit queued and failed recipient outcomes')
if (!/CREATE OR REPLACE FUNCTION public\.reconcile_email_campaign/.test(migration) || !/GRANT EXECUTE ON FUNCTION public\.reconcile_email_campaign\(uuid\) TO service_role/.test(migration)) failures.push('campaign reconciliation must exist and be callable only by service_role')
if (!/updated_at', staleBefore/.test(source) || !/updated_at', retryCutoff/.test(source)) failures.push('stale email claims must have a bounded recovery path')
if (!/ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now\(\)/.test(migration)) failures.push('email_events must define updated_at before recovery queries/indexes use it')
if (!/CREATE TRIGGER trg_email_events_touch_updated_at/.test(migration)) failures.push('email_events.updated_at must advance on state changes so stale claims can be recovered')
if (!/syncCampaignDelivery\(event, 'sent'\)/.test(source) || !/syncCampaignDelivery\(event, 'failed'\)/.test(source)) failures.push('provider outcomes must reconcile recipient rows and campaign totals')
if (!/safe retry pending/.test(source)) failures.push('ambiguous network outcomes must remain recoverable instead of being falsely finalized')
if (!/cron\.schedule\(\s*'avenize-email-service-recovery'/.test(recoverySchedule)) failures.push('email recovery must have an idempotently installed pg_cron schedule')
if (!/'\*\/5 \* \* \* \*'/.test(recoverySchedule)) failures.push('email recovery schedule must run every five minutes')
if (!/name = 'email_service_cron_secret'/.test(recoverySchedule) || !/'x-cron-secret'/.test(recoverySchedule)) failures.push('email recovery must authenticate through the dedicated Vault cron secret')
if (!/jsonb_build_object\([\s\S]*?'action', 'process'[\s\S]*?'limit', 25/.test(recoverySchedule)) failures.push('email recovery schedule must invoke the bounded process action')
if (!/NULLIF\(decrypted_secret, ''\) IS NOT NULL/.test(recoverySchedule)) failures.push('email recovery must remain inert until its Vault secret exists')
if (!/verify_email_service_cron_secret/.test(source) || !/admin\.rpc\(\s*'verify_email_service_cron_secret'/.test(source)) failures.push('email-service must verify the cron header through the privileged Vault verifier')
if (/EMAIL_SERVICE_CRON_SECRET/.test(source)) failures.push('email-service must not depend on an unconfigured Edge Function environment secret')
if (!/vault\.create_secret\(/.test(cronAuthMigration) || !/email_service_cron_secret/.test(cronAuthMigration)) failures.push('email recovery must provision a dedicated Vault-only cron secret')
if (!/REVOKE ALL ON FUNCTION public\.verify_email_service_cron_secret\(text\)[\s\S]*?FROM PUBLIC, anon, authenticated/.test(cronAuthMigration) || !/GRANT EXECUTE ON FUNCTION public\.verify_email_service_cron_secret\(text\)[\s\S]*?TO service_role/.test(cronAuthMigration)) failures.push('Vault verifier must be callable only by service_role')

if (!/\.select\('id, status, payload'\)/.test(webhook)) failures.push('Resend webhook must load campaign correlation metadata')
if (!/for \(let attempt = 0; attempt < 3; attempt\+\+\)/.test(webhook) || !/\.eq\('status', effectiveStatus\)/.test(webhook)) failures.push('concurrent Resend webhooks must compare-and-set and retry without overwriting a newer delivery status')
if (!/rpc\('reconcile_email_campaign', \{ p_campaign_id: campaignId \}\)/.test(webhook)) failures.push('Resend webhook must reconcile campaign totals after provider status events')

if (failures.length) {
  console.error('SECURITY: email service audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: email service audit passed — atomic claim, idempotency, bounded recovery, Vault-authenticated cron, recipient sync, and privileged reconciliation.')
