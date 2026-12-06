#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts','utf8')
const targetGuard = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts','utf8')
const failures=[]
if(!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if(!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if(!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if(!/target\.protocol\s*!==\s*['"]https:/.test(targetGuard)) failures.push('webhook destinations must require HTTPS')
if(!/host === ['"]localhost['"]/.test(targetGuard) || !/a === 10/.test(targetGuard) || !/a === 127/.test(targetGuard) || !/a === 169 && b === 254/.test(targetGuard) || !/a === 172 && b >= 16 && b <= 31/.test(targetGuard) || !/a === 192/.test(targetGuard)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if(!/\.endsWith\(['"]\.local['"]\)/.test(targetGuard)||!/\.endsWith\(['"]\.internal['"]\)/.test(targetGuard)) failures.push('internal DNS suffixes must be blocked')
if(!/resolveDns\(host, ['"]A['"]\)/.test(targetGuard)||!/resolveDns\(host, ['"]AAAA['"]\)/.test(targetGuard)||!/addresses\.every\(isGloballyRoutableAddress\)/.test(targetGuard)||!/isPublicWebhookTarget\(webhook\.url/.test(dispatch)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
if(!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if(!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if(!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if(!/content-length/.test(dispatch)||!/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if(!/check_edge_rate_limit/.test(dispatch)||!/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if(failures.length){console.error('SECURITY: webhook egress audit failed:'); failures.forEach(f=>console.error(`- ${f}`)); process.exit(1)}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
