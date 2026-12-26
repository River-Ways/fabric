#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const delivery = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const target = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

// Shared target validator: syntax, HTTPS, credential, private-address and DNS checks.
if (!/target\.protocol !== ['"]https:/.test(target)) failures.push('webhook destinations must require HTTPS')
if (!/target\.username \|\| target\.password/.test(target)) failures.push('webhook URLs must reject embedded credentials')
if (!/host\.endsWith\(['"]\.local['"]\)/.test(target) || !/host\.endsWith\(['"]\.internal['"]\)/.test(target)) failures.push('internal DNS suffixes must be blocked')
if (!/resolveDns\(host, ['"]A['"]\)/.test(target) || !/resolveDns\(host, ['"]AAAA['"]\)/.test(target)) failures.push('webhook hostnames must resolve both A and AAAA records')
if (!/addresses\.every\(isGloballyRoutableAddress\)/.test(target)) failures.push('every resolved address must be globally routable')

// Both egress paths must use the shared validator, block redirects, and time out.
for (const [name, source] of [['dispatch-webhooks', dispatch], ['dispatch-webhook-deliveries', delivery]]) {
  if (!/isPublicWebhookTarget\(/.test(source)) failures.push(name + ' must use the shared SSRF target validator')
  if (!/redirect:\s*['"]manual['"]/.test(source)) failures.push(name + ' must not follow redirects to unchecked targets')
  if (!/AbortSignal\.timeout\(/.test(source)) failures.push(name + ' must enforce an outbound timeout')
  if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(source)) failures.push(name + ' must cap captured response bodies at 8 KiB')
  if (!/getReader\(\)/.test(source)) failures.push(name + ' must stream-limit response body capture')
}

if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)
    || !/req\.text\(\)/.test(dispatch)
    || !/new TextEncoder\(\)\.encode\(rawBody\)\.byteLength/.test(dispatch)) {
  failures.push('dispatch-webhooks must measure and cap the actual request body at 256 KiB')
}
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/event\.length\s*>\s*MAX_EVENT_LENGTH/.test(dispatch)) failures.push('dispatch-webhooks must bound event names')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('dispatch-webhooks must use the atomic database-backed rate limit')
if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(delivery)
    || !/new TextEncoder\(\)\.encode\(requestBody\)\.byteLength/.test(delivery)) {
  failures.push('dispatch-webhook-deliveries must cap outbound payloads at 256 KiB')
}
if (!/\.eq\(['"]status['"],\s*['"]pending['"]\)[\s\S]*?\.select\(['"]id['"]\)/.test(delivery)) {
  failures.push('dispatch-webhook-deliveries must atomically claim pending deliveries before sending')
}

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — shared DNS SSRF validation, HTTPS-only targets, no redirects, bounded payloads/responses, outbound timeouts and delivery claims enforced.')
