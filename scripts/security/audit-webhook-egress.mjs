#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const targetGuard = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

if (!/MAX_BODY_BYTES\\s*=\\s*256\\s*\\*\\s*1024/.test(dispatch) || !/req\\.text\\(\\)/.test(dispatch)) failures.push('dispatch-webhooks must cap and measure the actual request body')
if (!/Object\\.keys\\(payload\\)\\.length\\s*>\\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if (!/MAX_RESPONSE_BYTES\\s*=\\s*8\\s*\\*\\s*1024/.test(dispatch) || !/content-length/.test(dispatch) || !/getReader\\(\\)/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\\s*=\\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if (!/AbortSignal\\.timeout\\(WEBHOOK_TIMEOUT_MS\\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/redirect:\\s*['"]manual['"]/.test(dispatch)) failures.push('webhook egress must not follow redirects')
if (!/await isPublicWebhookTarget\\(webhook\\.url/.test(dispatch)) failures.push('each destination must pass the DNS-aware public-target guard before fetch')
if (!/export function isSafeWebhookUrlSyntax/.test(targetGuard) || !/target\\.protocol !== ['"]https:/.test(targetGuard)) failures.push('webhook destinations must require HTTPS and reject unsafe URL syntax')
if (!/export function isGloballyRoutableAddress/.test(targetGuard) || !/100 && b >= 64 && b <= 127/.test(targetGuard) || !/a === 169 && b === 254/.test(targetGuard) || !/a === 172 && b >= 16 && b <= 31/.test(targetGuard)) failures.push('private, loopback, link-local and carrier-grade NAT IPv4 ranges must be blocked')
if (!/Only global-unicast 2000::\\/3 addresses are allowed/.test(targetGuard)) failures.push('non-global IPv6 ranges must be blocked')
if (!/resolveDns\\(host, 'A'\\)/.test(targetGuard) || !/resolveDns\\(host, 'AAAA'\\)/.test(targetGuard) || !/addresses\\.every\\(isGloballyRoutableAddress\\)/.test(targetGuard)) failures.push('all A/AAAA answers must resolve and be globally routable')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error(`- ${failure}`))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, redirect blocking, rate limiting and outbound timeout enforced.')
