#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const deliveries = readFileSync('supabase/functions/dispatch-webhook-deliveries/index.ts', 'utf8')
const outboundUrl = readFileSync('supabase/functions/_shared/outbound-webhook-url.ts', 'utf8')
const failures = []
if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch) || !/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(deliveries)) failures.push('both dispatch paths must cap outbound/request bodies at 256 KiB')
if (!/new TextEncoder\(\)\.encode\(outboundBody\)\.byteLength\s*>\s*MAX_BODY_BYTES/.test(dispatch) || !/new TextEncoder\(\)\.encode\(outboundBody\)\.byteLength\s*>\s*MAX_BODY_BYTES/.test(deliveries)) failures.push('both dispatch paths must cap the serialized outbound body before fetch')
if (!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch) || !/Object\.keys\(delivery\.payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(deliveries)) failures.push('both dispatch paths must cap payload field count')
if (!/delivery\.event_type\.length\s*>\s*MAX_EVENT_LENGTH/.test(deliveries) || !/event\.length\s*>\s*MAX_EVENT_LENGTH/.test(dispatch)) failures.push('both dispatch paths must bound event names')
if (!/target\.protocol\s*!==\s*['"]https:/.test(outboundUrl)) failures.push('webhook destinations must require HTTPS')
if (!/host === ['"]localhost['"]/.test(outboundUrl) || !/host\.endsWith\(['"]\.local['"]\)/.test(outboundUrl) || !/host\.endsWith\(['"]\.internal['"]\)/.test(outboundUrl) || !/a === 10/.test(outboundUrl) || !/a === 127/.test(outboundUrl) || !/a === 169 && b === 254/.test(outboundUrl) || !/a === 172 && b >= 16 && b <= 31/.test(outboundUrl) || !/a === 192[\s\S]{0,160}b === 168/.test(outboundUrl)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if (!/resolveDns\(host, ['"]A['"]\)/.test(outboundUrl) || !/resolveDns\(host, ['"]AAAA['"]\)/.test(outboundUrl) || !/addresses\.every\(isGloballyRoutableAddress\)/.test(outboundUrl)) failures.push('webhook hostnames must be resolved and private resolved addresses rejected')
for (const [name, source] of [['dispatch-webhooks', dispatch], ['dispatch-webhook-deliveries', deliveries]]) {
  if (!/isPublicWebhookTarget\(webhook\.url/.test(source)) failures.push(name + ' must call the shared DNS/SSRF guard')
  if (!/redirect:\s*['"]manual['"]/.test(source)) failures.push(name + ' must not follow redirects into private networks')
  if (!/AbortSignal\.timeout/.test(source)) failures.push(name + ' must enforce an outbound timeout')
}
if (!/readResponseBodyLimited\(response, MAX_RESPONSE_BYTES\)/.test(deliveries) || !/export async function readResponseBodyLimited/.test(outboundUrl) || !/getReader\(\)/.test(outboundUrl)) failures.push('retry delivery response capture must be streamed and size-bounded')
if (!/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(dispatch) || !/MAX_RESPONSE_BYTES\s*=\s*8\s*\*\s*1024/.test(deliveries)) failures.push('both dispatch paths must cap captured response bodies at 8 KiB')
if (!/content-length/.test(dispatch) || !/getReader\(\)/.test(dispatch)) failures.push('webhook response capture must enforce a streaming size limit')
if (!/check_edge_rate_limit/.test(dispatch) || !/WEBHOOK_REQUESTS_PER_MINUTE\s*=\s*60/.test(dispatch)) failures.push('webhook dispatch must use the atomic database-backed rate limit')
if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach(failure => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: webhook egress audit passed — both dispatchers enforce bounded payloads/responses, HTTPS-only public destinations, DNS SSRF guards, redirect refusal and outbound timeouts.')