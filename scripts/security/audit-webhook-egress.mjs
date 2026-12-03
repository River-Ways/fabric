#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts','utf8')
const urlPolicy = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts','utf8')
const policyTests = readFileSync('tests/security/outbound-webhook-url.test.ts','utf8')
const failures=[]
if(!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if(!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if(!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if(!/target\.protocol\s*!==\s*['"]https:/.test(urlPolicy)) failures.push('shared webhook URL policy must require HTTPS')
if(!/isGloballyRoutableAddress/.test(urlPolicy)||!/a\s*===\s*127/.test(urlPolicy)||!/a\s*===\s*169\s*&&\s*b\s*===\s*254/.test(urlPolicy)||!/a\s*===\s*10/.test(urlPolicy)||!/a\s*===\s*172/.test(urlPolicy)||!/a\s*===\s*192\s*&&\s*b\s*===\s*168/.test(urlPolicy)) failures.push('shared webhook URL policy must reject private, loopback and link-local IP ranges')
if(!/hostname\.endsWith\(['"]\.local['"]\)/.test(urlPolicy)||!/hostname\.endsWith\(['"]\.internal['"]\)/.test(urlPolicy)||!/hostname\.endsWith\(['"]\.localhost['"]\)/.test(urlPolicy)) failures.push('shared webhook URL policy must block internal DNS suffixes')
if(!/Deno\.resolveDns\(hostname,\s*recordType\)/.test(dispatch)||!/resolve\(hostname,\s*['"]A['"]\)/.test(urlPolicy)||!/resolve\(hostname,\s*['"]AAAA['"]\)/.test(urlPolicy)||!/addresses\.every\(isGloballyRoutableAddress\)/.test(urlPolicy)) failures.push('webhook hostnames must resolve A and AAAA records and reject any non-global address')
if(!/redirect:\s*['"]manual['"]/.test(dispatch)) failures.push('webhook egress must not follow redirects')
if(!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if(!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if(!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if(!/content-length/.test(dispatch)||!/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if(!/10\.0\.0\.1/.test(policyTests)||!/169\.254\.169\.254/.test(policyTests)||!/fc00::1/.test(policyTests)||!/fe80::1/.test(policyTests)) failures.push('webhook egress tests must cover private IPv4, link-local and private IPv6 addresses')
if(!/check_edge_rate_limit/.test(dispatch)||!/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if(failures.length){console.error('SECURITY: webhook egress audit failed:'); failures.forEach(f=>console.error(`- ${f}`)); process.exit(1)}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
