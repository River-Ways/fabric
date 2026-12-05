#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const helper = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

if (!/MAX_BODY_BYTES\\s*=\\s*256\\s*\\*\\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/req\\.text\\(\\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if (!/Object\\.keys\\(payload\\)\\.length\\s*>\\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')

if (!/isPublicWebhookTarget\\(webhook\\.url/.test(dispatch) || !/Deno\\.resolveDns\\(host,\\s*type\\)/.test(dispatch)) {
  failures.push('dispatch-webhooks must delegate targets to the shared DNS SSRF guard')
}
if (!/target\\.protocol\\s*!==\\s*['"]https:/.test(helper)) failures.push('webhook destinations must require HTTPS')
if (
  !/host === ['"]localhost['"]/.test(helper) ||
  !/host\\.endsWith\\(['"]\\.local['"]\\)/.test(helper) ||
  !/host\\.endsWith\\(['"]\\.internal['"]\\)/.test(helper)
) failures.push('private hostnames and internal DNS suffixes must be blocked')
if (
  !/a === 10/.test(helper) ||
  !/a === 127/.test(helper) ||
  !/a === 169\\s*&&\\s*b === 254/.test(helper) ||
  !/a === 172\\s*&&\\s*b >= 16\\s*&&\\s*b <= 31/.test(helper)
) failures.push('private, loopback and link-local IPv4 destinations must be blocked')
if (
  !/resolveDns\\(host, ['"]A['"]\\)/.test(helper) ||
  !/resolveDns\\(host, ['"]AAAA['"]\\)/.test(helper) ||
  !/addresses\\.every\\(isGloballyRoutableAddress\\)/.test(helper)
) failures.push('webhook hostnames must resolve A/AAAA and reject any private resolved address')
if (!/redirect:\\s*['"]manual['"]/.test(dispatch)) failures.push('webhook fetches must not follow redirects into private networks')

if (!/AbortSignal\\.timeout\\(WEBHOOK_TIMEOUT_MS\\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if (!/MAX_RESPONSE_BYTES\\s*=\\s*8\\s*\\*\\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if (!/content-length/.test(dispatch) || !/getReader\\(\\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\\s*=\\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error(`- ${failure}`))
  process.exit(1)
}

console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
