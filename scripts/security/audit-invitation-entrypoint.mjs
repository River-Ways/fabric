#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/portal-invitation-send/index.ts', 'utf8')
const portal = readFileSync('src/pages/CustomerPortal.tsx', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('portal invitations must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['invitation_id'\]\)/.test(source)) failures.push('portal invitations must accept only invitation_id from the client')
if (/body\.base_url|body\[['"]base_url['"]\]/.test(source)) failures.push('portal invitation URL must not be client-controlled')
const portalSends = portal.match(/functions\.invoke\(['"]portal-invitation-send['"]/g) || []
if (portalSends.length !== 2 || /functions\.invoke\(['"]portal-invitation-send['"],\s*\{\s*body:\s*\{[^}]*\bbase_url\b/s.test(portal)) failures.push('portal client must send exactly the server-approved invitation_id payload')
if (!/Deno\.env\.get\(['"]APP_URL['"]\)/.test(source) || !/allowedHosts/.test(source)) failures.push('portal invitation URL must derive from a configured HTTPS Avenize origin')
if (!/safeName/.test(source) || !/&amp;/.test(source) || !/&#39;/.test(source)) failures.push('portal invitation name must be HTML-escaped before interpolation')

if (failures.length) {
  console.error('SECURITY: invitation entrypoint audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: invitation entrypoint audit passed — strict payload, fixed Avenize origin, escaped HTML name.')
