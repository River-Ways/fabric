#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/portal-invitation-send/index.ts', 'utf8')
const preview = readFileSync('supabase/migrations/20261213000000_public_invite_preview_rpc.sql', 'utf8')
const inviteHardening = readFileSync('supabase/migrations/20260914171401_security_harden_invite_token_entrypoints_v1.sql', 'utf8')
const failures = []

if (!/parseStrictJsonObject/.test(source)) failures.push('portal invitations must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['invitation_id'\]\)/.test(source)) failures.push('portal invitations must accept only invitation_id from the client')
if (/body\.base_url|body\[['"]base_url['"]\]/.test(source)) failures.push('portal invitation URL must not be client-controlled')
if (!/Deno\.env\.get\(['"]APP_URL['"]\)/.test(source) || !/allowedHosts/.test(source)) failures.push('portal invitation URL must derive from a configured HTTPS Avenize origin')
if (!/safeName/.test(source) || !/&amp;/.test(source) || !/&#39;/.test(source)) failures.push('portal invitation name must be HTML-escaped before interpolation')

if (!/get_public_invite_preview/.test(preview) || !/SECURITY DEFINER/.test(preview)) failures.push('public invite preview must use a dedicated SECURITY DEFINER RPC')
if (!/length\(btrim\(p_token\)\)\s*=\s*64/.test(preview) || !/'\^\[0-9a-f\]\{64\}\$'/.test(preview)) failures.push('public invite preview must require a 256-bit hexadecimal token')
if (!/i\.used\s*=\s*false/.test(preview) || !/i\.expires_at\s+IS\s+NULL[\s\S]*i\.expires_at\s*>\s*now\(\)/.test(preview)) failures.push('public invite preview must exclude used and expired invitations')
if (!/GRANT EXECUTE ON FUNCTION public\.get_public_invite_preview\(text\) TO anon, authenticated/i.test(preview)) failures.push('public invite preview must be callable by invited users before signup')
if (!/Email mismatch/.test(inviteHardening) || !/GRANT EXECUTE ON FUNCTION public\.accept_invite\(text,\s*text\) TO authenticated/i.test(inviteHardening)) failures.push('invite acceptance must remain authenticated and enforce invited-email matching')

if (failures.length) {
  console.error('SECURITY: invitation entrypoint audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: invitation entrypoint audit passed — strict payload, fixed Avenize origin, capability-scoped preview, authenticated email-matched acceptance.')
