#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/portal-invitation-send/index.ts', 'utf8')
const portal = readFileSync('src/pages/CustomerPortal.tsx', 'utf8')
const authCallback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
const login = readFileSync('src/pages/Login.tsx', 'utf8')
const mfa = readFileSync('src/lib/mfa.ts', 'utf8')
const app = readFileSync('src/App.tsx', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('portal invitations must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['invitation_id'\]\)/.test(source)) failures.push('portal invitations must accept only invitation_id from the client')
if (/body\.base_url|body\[['"]base_url['"]\]/.test(source)) failures.push('portal invitation URL must not be client-controlled')
const portalSends = portal.match(/functions\.invoke\(['"]portal-invitation-send['"]/g) || []
if (portalSends.length !== 2 || /functions\.invoke\(['"]portal-invitation-send['"],\s*\{\s*body:\s*\{[^}]*\bbase_url\b/s.test(portal)) failures.push('portal client must send exactly the server-approved invitation_id payload')
if (!authCallback.includes("const inviteToken = searchParams.get('token')") || !authCallback.includes('navigate(`/login?mfa=1${inviteQuery}`')) failures.push('email-confirmed invitation token must survive an MFA challenge without persistent storage')
if (!login.includes("const inviteToken = searchParams.get('invite')") || !login.includes('if (inviteToken) return `/auth/callback?token=${encodeURIComponent(inviteToken)}`')) failures.push('login must resume the authenticated invitation callback after MFA')
if (!login.includes('if (!mfaCheckComplete || postLoginNavigationStarted.current || mfaChallenge) return')) failures.push('post-login routing must wait for the MFA session check')
if (!mfa.includes('throw error') || !app.includes('MFA gate could not verify the session security state') || !app.includes('setBlocked(true)') || !app.includes('setChecking(true)')) failures.push('MFA state lookup failures must fail closed before protected app rendering')
if (!login.includes('Could not verify MFA state after sign in') || !login.includes('setMfaCheckComplete(false)')) failures.push('password sign-in must stop routing when MFA state cannot be verified')
if (!authCallback.includes('Could not verify MFA state during authentication callback')) failures.push('authentication callback must stop when MFA state cannot be verified')
if (!/Deno\.env\.get\(['"]APP_URL['"]\)/.test(source) || !/allowedHosts/.test(source)) failures.push('portal invitation URL must derive from a configured HTTPS Avenize origin')
if (!/safeName/.test(source) || !/&amp;/.test(source) || !/&#39;/.test(source)) failures.push('portal invitation name must be HTML-escaped before interpolation')

if (failures.length) {
  console.error('SECURITY: invitation entrypoint audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: invitation entrypoint audit passed — strict payload, fixed Avenize origin, escaped HTML name.')
