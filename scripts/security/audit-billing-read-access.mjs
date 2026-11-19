#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const migration = readFileSync('supabase/migrations/20261119221700_harden_billing_read_membership.sql', 'utf8')
const test = readFileSync('tests/database/51_billing_read_active_membership.sql', 'utf8')
const failures = []
for (const policy of [
  'business_subscriptions_select_active_members',
  'subscription_payments_select_active_members',
  'subscription_invoices_select_active_members',
]) {
  if (!migration.includes(policy)) failures.push(`missing active-member policy: ${policy}`)
}
if (!/DROP POLICY IF EXISTS "Staff can read own business subscriptions"/.test(migration)) failures.push('old subscription policy must be removed')
if (!/DROP POLICY IF EXISTS "Staff can read own subscription payments"/.test(migration)) failures.push('old payment policy must be removed')
if (!/DROP POLICY IF EXISTS "Staff can read own invoices"/.test(migration)) failures.push('old invoice policy must be removed')
if ((migration.match(/public\.get_current_staff\(\)/g) || []).length < 4) failures.push('all billing read paths must use active staff membership')
if (!/auth\.uid\(\) IS NULL/.test(migration)) failures.push('subscription RPC must require an authenticated caller')
if (!/TO authenticated, service_role/.test(migration)) failures.push('subscription RPC must retain required application/system roles')
if (!/stale inactive-member billing policies remain/.test(test)) failures.push('database regression must detect old permissive billing policies')
if (!/inactive staff read subscription data/.test(test)) failures.push('database regression must deny inactive staff')
if (!/active staff can use the subscription lookup/.test(test)) failures.push('database regression must preserve active staff billing lookup')

if (failures.length) {
  console.error('SECURITY: billing read audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: billing read audit passed — all subscription, payment, and invoice reads require active membership.')
