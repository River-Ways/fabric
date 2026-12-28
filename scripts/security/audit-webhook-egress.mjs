#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const shared = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const deliveries = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const failures = []

// Shared URL policy: only HTTPS DNS hostnames; no credentials, IP literals,
// localhost/internal names, and no private/special-use IPv4 or IPv6 results.
if (!/target\.protocol\s*!==\s*'https:'/.test(shared)) failures.push('shared webhook URL policy must require HTTPS')
if (!/target\.username\s*\|\|\s*target\.password/.test(shared)) failures.push('webhook URL credentials must be rejected')
if (!/host\.endsWith\('\.local'\)/.test(shared) || !/host\.endsWith\('\.internal'\)/.test(shared)) failures.push('internal DNS suffixes must be rejected')
if (!/localhost/.test(shared) || !/ipv4Parts\(host\)/.test(shared) || !/host\.startsWith\('\['\)/.test(shared)) failures.push('localhost and IP-literal webhook destinations must be rejected')
if (!/isGloballyRoutableAddress/.test(shared) || !/addresses\.every\(isGloballyRoutableAddress\)/.test(shared)) failures.push('every resolved A/AAAA address must be globally routable')
if (!/resolveDns\(host, 'A'\)/.test(shared) || !/resolveDns\(host, 'AAAA'\)/.test(shared)) failures.push('both A and AAAA records must be resolved')
if (!/addresses\.length\s*>\s*0/.test(shared)) failures.push('DNS resolution must fail closed when no address is returned')

// Both outbound senders must use the shared validator and prevent redirects.
for (const [name, source] of [['dispatch-webhooks', dispatch], ['dispatch-webhook-deliveries', deliveries]]) {
  if (!/isPublicWebhookTarget\(/.test(source)) failures.push(name + ' must validate the destination with the shared URL policy')
  if (!/redirect:\s*['"]manual['"]/.test(source)) failures.push(name + ' must not follow redirects to an unvalidated destination')
  if (!/AbortSignal\.timeout\(/.test(source)) failures.push(name + ' must enforce an outbound timeout')
}

// Public event ingress bounds request/payload and applies an atomic rate limit.
if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch) || !/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must cap and measure the actual request body')
if (!/MAX_PAYLOAD_KEYS/.test(dispatch) || !/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch) || !/getReader\(\)/.test(dispatch)) failures.push('captured response bodies must be streamed and bounded')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

// Scheduled delivery worker must authenticate its internal caller before processing.
if (!/verify_webhook_dispatch_secret/.test(deliveries) || !/x-internal-secret/.test(deliveries)) failures.push('delivery worker must authenticate its internal caller')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — shared HTTPS/DNS SSRF policy, redirect blocking, timeouts, bounded ingress/egress, rate limiting and internal worker authentication verified.')
