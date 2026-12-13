#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const outbound = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

if (!/MAX_BODY_BYTES\\s*=\\s*256\\s*\\*\\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/req\\.text\\(\\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if (!/Object\\.keys\\(payload\\)\\.length\\s*>\\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')

// Destination validation is intentionally centralised in the shared helper;
// audit the enforcement there instead of requiring duplicated inline logic.
if (!/target\\.protocol\\s*!==\\s*['"]https:/.test(outbound) || !/isPublicWebhookTarget\\(webhook\\.url/.test(dispatch)) failures.push('webhook destinations must require HTTPS')
if (!/a\\s*===\\s*127/.test(outbound) || !/a\\s*===\\s*169\\s*&&\\s*b\\s*===\\s*254/.test(outbound) || !/isGloballyRoutableAddress/.test(outbound)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if (!/host\\.endsWith\\(['"]\\.local['"]\\)/.test(outbound) || !/host\\.endsWith\\(['"]\\.internal['"]\\)/.test(outbound)) failures.push('internal DNS suffixes must be blocked')
if (!/resolveDns\\(host, ['"]A['"]\\)/.test(outbound) || !/resolveDns\\(host, ['"]AAAA['"]\\)/.test(outbound) || !/addresses\\.every\\(isGloballyRoutableAddress\\)/.test(outbound) || !/Deno\\.resolveDns\\(host, type\\)/.test(dispatch)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
if (!/AbortSignal\\.timeout\\(WEBHOOK_TIMEOUT_MS\\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/redirect:\\s*['"]manual['"]/.test(dispatch)) failures.push('webhook redirects must be disabled to prevent redirect-based SSRF')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if (!/MAX_RESPONSE_BYTES\\s*=\\s*8\\s*\\*\\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if (!/content-length/.test(dispatch) || !/getReader\\(\\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\\s*=\\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error(`- ${failure}`))
  process.exit(1)
}

console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, redirect protection, rate limiting and outbound timeout enforced.')
