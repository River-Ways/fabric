#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/campaign-send/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject\(req\)/.test(source)) failures.push('campaign send must enforce bounded strict JSON parsing')
if (!/rejectUnknownFields\(body,\s*\['campaignId'\]\)/.test(source)) failures.push('campaign send must reject unknown request fields')
if (!/select\(['"]id,business_id,is_active,active,role['"]\)/.test(source)) failures.push('campaign send must resolve the caller role server-side')
const roleGuard = source.indexOf("if (!['owner', 'admin', 'manager'].includes(staff.role))")
const campaignRead = source.indexOf(".from('email_campaigns').select('*')")
if (roleGuard < 0 || campaignRead < 0 || roleGuard > campaignRead) failures.push('campaign send must authorize owner/admin/manager before reading or mutating campaigns')
if (!/\.in\('status',\s*\['draft',\s*'scheduled'\]\)/.test(source) || !/\.select\('id'\)\s*\.maybeSingle\(\)/.test(source)) failures.push('campaign send must atomically claim only draft/scheduled campaigns')
if (!/if \(!claimedCampaign\)/.test(source)) failures.push('campaign send must reject duplicate/concurrent sends when atomic claim fails')
if (!/queuedEvents\.push\(\{ eventId: event\.id, sendId: sendRow\.id \}\)/.test(source)) failures.push('campaign send must retain the exact event IDs created for this campaign')
if (!/action:\s*'send',\s*emailEventId:\s*queued\.eventId/.test(source)) failures.push('campaign send must process only its own queued event IDs, not drain the global queue')
if (!/result\?\.status === 'sent'/.test(source) || !/sent_count:\s*sent/.test(source)) failures.push('campaign sent_count must reflect confirmed provider sends, not queued rows')
if (/action:\s*'process',\s*limit:\s*Math\.min\(sent,\s*100\)/.test(source)) failures.push('campaign send must not use the global queue processor for campaign delivery accounting')
if (!/pending > 0 \? 'sending' : failed > 0 \? 'paused' : 'sent'/.test(source)) failures.push('campaigns with failed recipients must not be labelled sent or cancelled; completed failures must be paused')

if (!/campaign_id: campaign\\.id, email_send_id: sendRow\\.id/.test(source)) failures.push('each transactional event must carry campaign/send IDs for recovery reconciliation')
if (!/rpc\\('reconcile_email_campaign', \\{ p_campaign_id: campaign\\.id \\}\\)/.test(source)) failures.push('campaign endpoint must reconcile from the authoritative recipient ledger')

if (failures.length) {
  console.error('SECURITY: campaign send audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: campaign send audit passed — strict request, server-side role gate, atomic send claim, campaign-specific delivery, and confirmed sent counts.')
