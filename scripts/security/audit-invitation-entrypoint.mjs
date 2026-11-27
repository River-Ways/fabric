#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/portal-invitation-send/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('portal invitations must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['invitation_id'\]\)/.test(source)) failures.push('portal invitations must accept only invitation_id from the client')
if (/body\.base_url|body\[['"]base_url['"]\]/.test(source)) failures.push('portal invitation URL must not be client-controlled')
if (!/Deno\.env\.get\(['"]APP_URL['"]\)/.test(source) || !/allowedHosts/.test(source)) failures.push('portal invitation URL must derive from a configured HTTPS Avenize origin')
if (!/safeName/.test(source) || !/&amp;/.test(source) || !/&#39;/.test(source)) failures.push('portal invitation name must be HTML-escaped before interpolation')
if (/Access-Control-Allow-Origin['"]\s*:\s*['"]\*['"]/.test(source)) failures.push('portal invitation CORS must not allow every origin')
if (!/if \(origin && !ALLOWED_ORIGINS\.has\(origin\)\)/.test(source)) failures.push('portal invitation requests must reject unapproved browser origins')
if (!/\.eq\('active', true\)[\s\S]*?\.eq\('is_active', true\)/.test(source)) failures.push('portal invitation sender must have an active membership')
if (!/\['owner', 'admin', 'manager'\]/.test(source)) failures.push('only owner, admin, or manager may send portal invitations')
if (/payload:\s*\{[^}]*\burl\s*:/s.test(source)) failures.push('email audit payload must not store the bearer invitation URL')
if (!/encodeURIComponent\(invitation\.token\)/.test(source)) failures.push('invitation token must be encoded when placed in the URL')

if (failures.length) {
  console.error('SECURITY: invitation entrypoint audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: invitation entrypoint audit passed — strict payload, exact origins, active role boundary, and no token in audit payload.')
