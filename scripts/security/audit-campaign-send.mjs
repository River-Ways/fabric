#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/campaign-send/index.ts', 'utf8')
const membershipSource = readFileSync('supabase/functions/_shared/active-business.ts', 'utf8')
const failures = []

if (!/parseStrictJsonObject\(req\)/.test(source)) failures.push('campaign send must enforce bounded strict JSON parsing')
if (!/rejectUnknownFields\(body,\s*\['campaignId',\s*'business_id'\]\)/.test(source)) {
  failures.push('campaign send must reject unknown fields and allow only campaignId plus the validated business selector')
}
if (!/resolveActiveStaffMembership\(userClient,\s*userData\.user\.id,\s*body\.business_id\)/.test(source)) {
  failures.push('campaign send must resolve the requested business through the server-owned membership resolver')
}
if (!/if\s*\(!resolution\.membership\)/.test(source)) failures.push('campaign send must fail closed when active membership resolution fails')
if (!/if\s*\(!\['owner',\s*'admin',\s*'manager'\]\.includes\(staff\.role\)\)/.test(source)) {
  failures.push('campaign send must resolve the caller role server-side and restrict sending to owner/admin/manager')
}
if (!/client\.rpc\(['"]get_current_accessible_businesses['"]\)/.test(membershipSource)) {
  failures.push('active-business resolver must use the server-owned accessible-business RPC')
}
if (!/\.from\(['"]staff['"]\)\s*\.select\(['"]id,business_id,role,active,is_active['"]\)/.test(membershipSource)) {
  failures.push('active-business resolver must read the caller staff role and active flags from the selected business')
}
if (!/row\.active !== false && row\.is_active !== false/.test(membershipSource)) {
  failures.push('active-business resolver must reject inactive direct staff memberships')
}

const roleGuard = source.indexOf("if (!['owner', 'admin', 'manager'].includes(staff.role))")
const campaignRead = source.indexOf(".from('email_campaigns').select('*')")
if (roleGuard < 0 || campaignRead < 0 || roleGuard > campaignRead) {
  failures.push('campaign send must authorize owner/admin/manager before reading or mutating campaigns')
}
if (!/\.in\('status',\s*\['draft',\s*'scheduled'\]\)/.test(source) || !/\.select\('id'\)\s*\.maybeSingle\(\)/.test(source)) {
  failures.push('campaign send must atomically claim only draft/scheduled campaigns')
}
if (!/if \(!claimedCampaign\)/.test(source)) failures.push('campaign send must reject duplicate/concurrent sends when atomic claim fails')
if (!/queuedEvents\.push\(\{ eventId: event\.id, sendId: sendRow\.id \}\)/.test(source)) {
  failures.push('campaign send must retain exact event and recipient IDs')
}
if (!/action:\s*'send',\s*emailEventId:\s*queued\.eventId/.test(source)) {
  failures.push('campaign send must process only its own queued event IDs')
}
if (!/campaign_id: campaign\.id, email_send_id: sendRow\.id/.test(source)) {
  failures.push('each transactional event must carry campaign/send IDs for recovery reconciliation')
}
if (!/rpc\('reconcile_email_campaign', \{ p_campaign_id: campaign\.id \}\)/.test(source)) {
  failures.push('campaign endpoint must reconcile from the authoritative recipient ledger')
}
if (/action:\s*'process',\s*limit:\s*Math\.min\(sent,\s*100\)/.test(source)) {
  failures.push('campaign send must not drain the global queue for campaign delivery accounting')
}
if (/sent_count:\s*sent/.test(source)) {
  failures.push('campaign endpoint must not overwrite authoritative counts with request-local counters')
}

if (failures.length) {
  console.error('SECURITY: campaign send audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: campaign send audit passed — strict input, server-resolved active membership and role, atomic campaign claim, event-specific sends, and authoritative reconciliation.')
