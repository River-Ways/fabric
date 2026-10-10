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

if (failures.length) {
  console.error('SECURITY: campaign send audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: campaign send audit passed — strict request, server-side role gate, and atomic send claim.')
