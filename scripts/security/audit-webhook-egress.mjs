#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts','utf8')
// The SSRF guards live in a shared module (they are reused by other egress
// paths), so the gate must inspect BOTH the module that implements them and the
// caller that invokes them. Checking only index.ts for inlined patterns was a
// stale gate: it reported the guards missing after they were correctly
// extracted. This still fails if any guard is deleted from either place.
const guard = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts','utf8')
const failures=[]
if(!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if(!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if(!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if(!/protocol\s*!==\s*['"]https:/.test(guard)) failures.push('webhook destinations must require HTTPS')
if(!/isPublicWebhookTarget/.test(dispatch)||!/isPublicWebhookTarget/.test(guard)) failures.push('webhook dispatch must run every destination through the shared SSRF guard')
if(!/127[\s\S]{0,400}169\s*&&\s*b\s*===\s*254/.test(guard.replace(/\s+/g,' '))&&!/a === 169 && b === 254/.test(guard)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if(!/\.endsWith\(['"]\.local['"]\)/.test(guard)||!/\.endsWith\(['"]\.internal['"]\)/.test(guard)) failures.push('internal DNS suffixes must be blocked')
if(!/resolveDns/.test(guard)||!/Deno\.resolveDns\(host,\s*type\)/.test(dispatch)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
if(!/redirect:\s*['"]manual['"]/.test(dispatch)) failures.push('webhook egress must disable redirects so a public host cannot redirect into a private network')
if(!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if(!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')
if(!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch)) failures.push('captured webhook response bodies must be bounded')
if(!/content-length/.test(dispatch)||!/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a size limit')
if(!/check_edge_rate_limit/.test(dispatch)||!/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if(failures.length){console.error('SECURITY: webhook egress audit failed:'); failures.forEach(f=>console.error(`- ${f}`)); process.exit(1)}
console.log('SECURITY: webhook egress audit passed — bounded input/output, HTTPS-only public destinations, DNS SSRF guards, rate limiting and outbound timeout enforced.')
