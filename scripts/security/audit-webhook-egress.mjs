#!/usr/bin/env node
import { readFileSync } from 'node:fs'

// Audit the exact implementation used by the deployed dispatcher. The former
// check inspected the retired dispatch-webhooks path and duplicated stale
// inline-guard assumptions, while the active dispatcher delegates SSRF checks
// to the shared outbound-webhook-url module.
const dispatcher = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const egress = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

if (!/isPublicWebhookTarget\(webhook\.url/.test(dispatcher)) failures.push('active dispatcher must call the shared public-target validator')
if (!/export function isSafeWebhookUrlSyntax/.test(egress)) failures.push('shared URL validator must be present')
if (!/target\.protocol\s*!==\s*'https:'/.test(egress)) failures.push('webhook destinations must require HTTPS')
if (!/target\.username\s*\|\|\s*target\.password/.test(egress)) failures.push('webhook URLs must reject embedded credentials')
if (!/host\.endsWith\('\.local'\)/.test(egress) || !/host\.endsWith\('\.internal'\)/.test(egress)) failures.push('internal DNS suffixes must be blocked')
if (!/host\.startsWith\('\['\).*host\.includes\(': '\)/.test(egress) && !/host\.startsWith\('\['\) \|\| host\.includes\(': '\)/.test(egress)) {
  if (!/host\.startsWith\('\['\) \|\| host\.includes\(': '\)/.test(egress)) failures.push('direct IPv6 literals must be rejected')
}
if (!/ipv4Parts\(host\)/.test(egress)) failures.push('direct IPv4 literals must be rejected')
if (!/resolveDns\(host, 'A'\)/.test(egress) || !/resolveDns\(host, 'AAAA'\)/.test(egress)) failures.push('webhook hostnames must resolve both A and AAAA records')
if (!/addresses\.length\s*>\s*0/.test(egress) || !/addresses\.every\(isGloballyRoutableAddress\)/.test(egress)) failures.push('DNS must fail closed unless every resolved address is globally routable')
if (!/redirect:\s*'manual'/.test(dispatcher)) failures.push('webhook fetch must not follow redirects into private networks')
if (!/AbortSignal\.timeout\(/.test(dispatcher)) failures.push('webhook egress must have a hard timeout')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error(`- ${failure}`))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — active dispatcher uses HTTPS-only shared URL validation, A/AAAA SSRF checks, redirect blocking and bounded outbound requests.')
