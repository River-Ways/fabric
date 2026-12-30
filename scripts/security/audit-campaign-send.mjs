#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/campaign-send/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject\(req\)/.test(source)) failures.push('campaign send must enforce bounded strict JSON parsing')
if (!/rejectUnknownFields\(body,\s*\['campaignId'\]\)/.test(source)) failures.push('campaign send must reject unknown request fields')
if (!/select\(['"]id,business_id,is_active,active,role['"]\)/.test(source)) failures.push('campaign send must resolve the caller role server-side')
const roleGuard = source.indexOf('const authorizedStaffRows = Array.from(rolesByBusiness.entries()).flatMap')
const campaignReadMatch = source.match(/\\.from\\('email_campaigns'\\)\\s*\\.select\\('\\*'\\)/)
const campaignRead = campaignReadMatch?.index ?? -1
if (roleGuard < 0 || campaignRead < 0 || roleGuard > campaignRead) failures.push('campaign send must resolve elevated roles before reading or mutating campaigns')
if (!/\.in\('business_id',\s*authorizedBusinessIds\)/.test(source)) failures.push('campaign reads must be scoped only to businesses where the caller has an unambiguous owner/admin/manager role')
if (!/if \(roles\.size !== 1\) return \[\]/.test(source)) failures.push('campaign send must fail closed on conflicting duplicate membership roles')
if (!/\.in\('status',\s*\['draft',\s*'scheduled'\]\)/.test(source) || !/\.select\('id'\)\s*\.maybeSingle\(\)/.test(source)) failures.push('campaign send must atomically claim only draft/scheduled campaigns')
if (!/if \(!claimedCampaign\)/.test(source)) failures.push('campaign send must reject duplicate/concurrent sends when atomic claim fails')
if (!/queuedEvents\.push\(\{ eventId: event\.id, sendId: sendRow\.id \}\)/.test(source)) failures.push('campaign send must retain exact event and recipient IDs')
if (!/action:\s*'send',\s*emailEventId:\s*queued\.eventId/.test(source)) failures.push('campaign send must process only its own queued event IDs')
if (!/campaign_id: campaign\.id, email_send_id: sendRow\.id/.test(source)) failures.push('each transactional event must carry campaign/send IDs for recovery reconciliation')
if (!/rpc\('reconcile_email_campaign', \{ p_campaign_id: campaign\.id \}\)/.test(source)) failures.push('campaign endpoint must reconcile from the authoritative recipient ledger')
if (/action:\s*'process',\s*limit:\s*Math\.min\(sent,\s*100\)/.test(source)) failures.push('campaign send must not drain the global queue for campaign delivery accounting')
if (/sent_count:\s*sent/.test(source)) failures.push('campaign endpoint must not overwrite authoritative counts with request-local counters')

if (failures.length) {
  console.error('SECURITY: campaign send audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: campaign send audit passed — strict input, role gate, atomic campaign claim, event-specific sends, and authoritative reconciliation.')
