#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/email-service/index.ts', 'utf8')
const migration = readFileSync('supabase/migrations/20261010100000_email_events_processing_claim.sql', 'utf8')
const failures = []

if (!/update\(\{ status: 'processing', error: null \}\)[\s\S]*?\.eq\('id', eventId\)[\s\S]*?\.eq\('status', 'queued'\)[\s\S]*?\.select\('id'\)[\s\S]*?\.maybeSingle\(\)/.test(source)) failures.push('email-service must atomically claim only queued events before provider delivery')
if (!/if \(!claimed\)[\s\S]*?return \{ id: eventId, status: currentRows\?\.\[0\]\?\.status \|\| 'missing' \}/.test(source)) failures.push('losing concurrent senders must return current event state without sending')
if (!/'Idempotency-Key': event\.id/.test(source)) failures.push('provider request must use the stable event ID as its idempotency key')
if (!/\.eq\('id', eventId\)\.eq\('status', 'processing'\)/.test(source)) failures.push('failure transitions must be conditional on the event still being processing')
if (!/status IN \('queued','processing','sent','delivered','opened','bounced','complained','failed','cancelled'\)/.test(migration)) failures.push('database constraint must permit the processing claim state')

if (failures.length) {
  console.error('SECURITY: email service audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: email service audit passed — atomic claim, concurrency loser handling, idempotency key, conditional failures, and database state constraint.')
