#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const deliveries = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const target = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const tests = readFileSync('tests/security/outbound-webhook-url.test.ts', 'utf8')
const failures = []

// Request bounds and abuse controls.
if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/readBoundedRequestBody\(req,\s*MAX_BODY_BYTES\)/.test(dispatch) || !/export async function readBoundedRequestBody/.test(target)) failures.push('dispatch-webhooks must stream-limit request bodies before buffering')
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('dispatch-webhooks must bound event names')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

// Validate the shared SSRF guard, rather than requiring its implementation to
// be duplicated inside each Edge Function entrypoint.
if (!/target\.protocol\s*!==\s*['"]https:/.test(target)) failures.push('webhook destinations must require HTTPS')
if (!/target\.username\s*\|\|\s*target\.password/.test(target)) failures.push('webhook URL credentials must be rejected')
if (!/host\.endsWith\(['"]\.local['"]\)/.test(target) || !/host\.endsWith\(['"]\.internal['"]\)/.test(target)) failures.push('internal DNS suffixes must be blocked')
if (!/host\.startsWith\(['"]\[['"]\)/.test(target) || !/ipv4Parts\(host\)/.test(target)) failures.push('direct IPv4 and IPv6 literals must be rejected')
if (!/resolveDns\(host,\s*['"]A['"]\)/.test(target) || !/resolveDns\(host,\s*['"]AAAA['"]\)/.test(target)) failures.push('webhook hostnames must resolve both A and AAAA records')
if (!/addresses\.length\s*>\s*0/.test(target) || !/addresses\.every\(isGloballyRoutableAddress\)/.test(target)) failures.push('DNS must fail closed unless every resolved address is globally routable')
if (!/isPublicWebhookTarget\(webhook\.url/.test(dispatch) || !/isPublicWebhookTarget\(webhook\.url/.test(deliveries)) failures.push('both webhook dispatch paths must call the shared SSRF guard')

// Redirects must not allow a public endpoint to bounce the request to a private
// address after the preflight DNS validation.
if (!/redirect:\s*['"]manual['"]/.test(dispatch) || !/redirect:\s*['"]manual['"]/.test(deliveries)) failures.push('both webhook dispatch paths must disable automatic redirects')

// Bound response capture in both delivery paths. The queue worker uses the
// shared streaming reader; the legacy dispatcher keeps an equivalent bounded
// streaming implementation.
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch) || !/content-length/.test(dispatch) || !/getReader\(\)/.test(dispatch)) failures.push('dispatch-webhooks response capture must be bounded while streaming')
if (!/readBoundedResponseBody\(response,\s*8\s*\*\s*1024\)/.test(deliveries) || !/export async function readBoundedResponseBody/.test(target)) failures.push('queued webhook delivery response capture must use the bounded streaming reader')
if (!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch) || !/AbortSignal\.timeout/.test(deliveries)) failures.push('webhook egress must have a hard timeout')

// Keep the security boundary backed by tests for mixed DNS answers, empty DNS,
// private address rejection, and bounded response capture.
if (!/169\.254\.169\.254/.test(tests) || !/10\.0\.0\.2/.test(tests) || !/resolverFor\(\{\}\)/.test(tests)) failures.push('SSRF tests must cover metadata/private addresses and DNS failure')
if (!/readBoundedRequestBody/.test(tests) || !/ReadableStream/.test(tests)) failures.push('webhook tests must cover request streaming limits')
if (!/readBoundedResponseBody/.test(tests) || !/8193/.test(tests)) failures.push('webhook tests must cover response body size enforcement')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error(`- ${failure}`))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, disabled redirects, rate limiting and outbound timeout enforced.')
