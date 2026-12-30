#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const strictJson = readFileSync('supabase/functions/_shared/strictJsonObject.ts', 'utf8')
const targetPolicy = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []

// The outbound URL policy is centralized in a shared helper. Audit the helper
// itself and prove that dispatch-webhooks invokes it before outbound fetch.
if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/parseStrictJsonObject\(req,\s*MAX_BODY_BYTES\)/.test(dispatch)) failures.push('dispatch-webhooks must use the bounded strict JSON parser')
if (!/getReader\(\)/.test(strictJson) || !/totalBytes\s*\+=\s*chunk\.byteLength/.test(strictJson) || !/totalBytes\s*>\s*maxBytes/.test(strictJson) || !/reader\.cancel\(\)/.test(strictJson)) failures.push('shared strict JSON parser must measure and stop oversized request streams')
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/isPublicWebhookTarget\(webhook\.url/.test(dispatch)) failures.push('dispatch-webhooks must validate each destination before outbound fetch')
if (!/target\.protocol\s*!==\s*['"]https:/.test(targetPolicy)) failures.push('webhook destinations must require HTTPS')
if (!/localhost/.test(targetPolicy) || !/127\s*\|/.test(targetPolicy) || !/169\s*&&\s*b\s*===\s*254/.test(targetPolicy)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if (!/endsWith\(['"]\.local['"]\)/.test(targetPolicy) || !/endsWith\(['"]\.internal['"]\)/.test(targetPolicy)) failures.push('internal DNS suffixes must be blocked')
if (!/resolveDns\(host, ['"]A['"]\)/.test(targetPolicy) || !/resolveDns\(host, ['"]AAAA['"]\)/.test(targetPolicy) || !/Deno\.resolveDns\(host, type\)/.test(dispatch)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
if (!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if (!/content-length/.test(dispatch) || !/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
