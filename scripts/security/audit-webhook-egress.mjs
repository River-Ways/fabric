#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const dispatch = readFileSync('supabase/functions/dispatch-webhooks/index.ts', 'utf8')
const failures = []

if (!/MAX_BODY_BYTES\s*=\s*256\s*\*\s*1024/.test(dispatch)) failures.push('dispatch-webhooks must cap request bodies at 256 KiB')
if (!/req\.text\(\)/.test(dispatch)) failures.push('dispatch-webhooks must measure the actual request body')
if (!/Object\.keys\(payload\)\.length\s*>\s*MAX_PAYLOAD_KEYS/.test(dispatch)) failures.push('dispatch-webhooks must cap payload field count')
if (!/url\.protocol\s*!==\s*['"]https:/.test(dispatch)) failures.push('webhook destinations must require HTTPS')
if (!/localhost[\s\S]{0,200}127\.0\.0\.1[\s\S]{0,200}169\.254\./.test(dispatch)) failures.push('private/loopback/link-local webhook destinations must be blocked')
if (!/\.endsWith\(['"]\.local['"]\)[\s\S]{0,100}\.endsWith\(['"]\.internal['"]\)/.test(dispatch)) failures.push('internal DNS suffixes must be blocked')
if (!/AbortSignal\.timeout\(WEBHOOK_TIMEOUT_MS\)/.test(dispatch)) failures.push('webhook egress must have a hard timeout')
if (!/MAX_EVENT_LENGTH/.test(dispatch)) failures.push('event names must be bounded')

if (failures.length) {
  console.error('SECURITY: webhook egress audit failed:')
  failures.forEach((finding) => console.error(`- ${finding}`))
  process.exit(1)
}

console.log('SECURITY: webhook egress audit passed — bounded input, HTTPS-only public destinations, SSRF guards and outbound timeout enforced.')
