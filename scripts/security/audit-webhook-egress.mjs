#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts','utf8')
const target = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts','utf8')
const failures=[]
if(!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if(!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if(!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if(!/isPublicWebhookTarget\(webhook\.url,[\s\S]{0,160}Deno\.resolveDns\(host, type\)/.test(dispatch)) failures.push('dispatch-webhooks must use the shared DNS-aware public-target validator')
if(!/target\.protocol\s*!==\s*['"]https:/.test(target)) failures.push('webhook destinations must require HTTPS')
if(!/host\s*===\s*['"]localhost['"]/.test(target)||!/a\s*===\s*127/.test(target)||!/a\s*===\s*169\s*&&\s*b\s*===\s*254/.test(target)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if(!/host\.endsWith\(['"]\.local['"]\)/.test(target)||!/host\.endsWith\(['"]\.internal['"]\)/.test(target)) failures.push('internal DNS suffixes must be blocked')
if(!/resolveDns\(host, ['"]A['"]\)/.test(target)||!/resolveDns\(host, ['"]AAAA['"]\)/.test(target)||!/addresses\.every\(isGloballyRoutableAddress\)/.test(target)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
if(!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if(!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if(!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if(!/content-length/.test(dispatch)||!/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if(!/check_edge_rate_limit/.test(dispatch)||!/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if(!/redirect:\s*['"]manual['"]/.test(dispatch)) failures.push('webhook dispatch must not follow redirects into private networks')
if(failures.length){console.error('SECURITY: webhook egress audit failed:'); failures.forEach(f=>console.error(`- ${f}`)); process.exit(1)}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
