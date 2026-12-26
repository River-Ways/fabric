#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const deliveries = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const shared = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const tests = readFileSync('tests/security/outbound-webhook-url.test.ts', 'utf8')
const failures = []

if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('dispatch-webhooks must bound event names')
if (!/target\.protocol\s*!==\s*['"]https:/.test(shared)) failures.push('shared webhook URL validator must require HTTPS')
if (!/localhost/.test(shared) || !/\.endsWith\(['"]\.local['"]\)/.test(shared) || !/\.endsWith\(['"]\.internal['"]\)/.test(shared)) failures.push('shared webhook URL validator must reject localhost and internal DNS suffixes')
if (!/isGloballyRoutableAddress/.test(shared) || !/resolveDns\(host, 'A'\)/.test(shared) || !/resolveDns\(host, 'AAAA'\)/.test(shared) || !/Deno\.resolveDns\(host, type\)/.test(dispatch) || !/Deno\.resolveDns\(host, type\)/.test(deliveries)) failures.push('both webhook dispatchers must resolve A/AAAA records and reject non-global addresses')
if (!/169\.254\.169\.254/.test(tests) || !/127\.0\.0\.1/.test(tests) || !/10\.0\.0\.1/.test(tests) || !/db\.internal/.test(tests)) failures.push('SSRF regression tests must cover metadata, loopback, private and internal DNS targets')
if (!/redirect:\s*['"]manual['"]/.test(dispatch) || !/redirect:\s*['"]manual['"]/.test(deliveries)) failures.push('both webhook dispatchers must refuse automatic redirects')
if (!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch) || !/getReader\(\)/.test(dispatch)) failures.push('dispatch-webhooks response capture must enforce an 8 KiB streaming limit')
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(deliveries) || !/getReader\(\)/.test(deliveries)) failures.push('delivery dispatcher response capture must enforce an 8 KiB streaming limit')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — shared HTTPS/DNS validation, redirect refusal, bounded input/output, rate limiting and outbound timeout are present.')
