#!/usr/bin/env node
/**
 * Live SECURITY DEFINER grant-surface audit.
 *
 * Lists every SECURITY DEFINER function in `public` that a client role
 * (`anon` / `authenticated`) can EXECUTE, and classifies each one:
 *
 *   guarded    — the body references a known authorization predicate
 *                (membership helper, auth.uid(), a platform-admin gate, or a
 *                JWT claim check), so the function authorizes its own caller.
 *   public     — deliberately reachable by design (token-gated portals, the
 *                pre-auth rate-limit protocol, the API-key verifier, guest
 *                meeting joins). Named in PUBLIC_BY_DESIGN.
 *   suspect    — client-callable, SECURITY DEFINER, and neither guarded nor
 *                explicitly public. These are the over-granted surface: they
 *                bypass RLS, so if the body does not authorize the caller the
 *                function is reachable cross-tenant. Each must be triaged.
 *
 * The classification is heuristic. A `suspect` row is a candidate to review,
 * not a confirmed exploit; confirming one requires tracing the body against a
 * synthetic tenant (see tests/database/32_tenant_rpc_authorization.sql and
 * tests/database/46_resource_ownership_authorization.sql for the pattern).
 *
 * Usage:
 *   node scripts/security/audit-live-grant-surface.mjs            # uses $SUPABASE_DB_URL
 *   node scripts/security/audit-live-grant-surface.mjs --json     # machine output
 *   node scripts/security/audit-live-grant-surface.mjs --db "$URL"
 *
 * Exits 0 always (it is a measurement), unless --strict is passed and any
 * suspect exists, in which case it exits 1. Without a reachable database it
 * reports SKIPPED and exits 0, so it can sit in a gate that may run offline.
 */
import { execFileSync } from 'node:child_process'

const args = process.argv.slice(2)
const asJson = args.includes('--json')
const strict = args.includes('--strict')
const dbIndex = args.indexOf('--db')
const dbUrl = dbIndex >= 0 ? args[dbIndex + 1] : process.env.SUPABASE_DB_URL

// Authorization predicates that prove a function authorizes its own caller.
const GUARD = [
  'assert_business_access', 'is_business_member', 'get_current_staff',
  'get_current_accessible_businesses', 'has_business_role',
  'export_authority_for_user', 'auth\\.uid\\(\\)', 'is_riverways_admin',
  'is_platform_admin', 'is_business_member', 'has_permission',
  'user_has_business_access', 'request\\.jwt', 'is_org_member',
  '_governance_guard', 'is_riverways_admin', 'governance_guard',
].join('|')

// Deliberately client-reachable: token-gated portals, the pre-auth rate-limit
// protocol, the API-key verifier, guest meeting joins, and public catalogs.
const PUBLIC_BY_DESIGN = new Set([
  'get_quote_by_token', 'respond_to_quote', 'get_signature_request_by_token',
  'mark_signature_viewed', 'record_signature', 'decline_signature',
  'get_invite_info', 'get_public_profile', 'get_enabled_sso_providers',
  'book_appointment_by_slug', 'get_public_business_services',
  'check_auth_rate_limit', 'record_auth_failure', 'reset_auth_rate_limit',
  'log_security_event', 'send_meeting_chat_guest', 'get_meeting_by_token',
  'join_meeting', 'verify_api_key', 'increment_capture_view',
  'get_business_by_slug', 'get_public_booking_page',
  // Static catalogs / schema introspection — no tenant data in the body.
  'get_automation_actions', 'get_automation_triggers', 'contract_function_status',
  'integrity_dependency_exists', 'get_sso_login_options',
  'accept_portal_invitation', 'verify_portal_session',
  // Public pricing / currency catalogs — read only platform-global reference
  // tables (pricing_tiers, exchange_rates, platform_country_pricing,
  // avenize_country_localizations); no tenant data, no outbound fetch.
  'get_pricing_tiers', 'plan_price_usd_cents', 'get_exchange_rate',
  'convert_currency', 'get_public_country_options', 'get_public_regional_pricing',
])

const SQL = `
with fns as (
  select p.proname,
         pg_get_function_identity_arguments(p.oid) as args,
         p.prosrc as body,
         has_function_privilege('anon', p.oid, 'EXECUTE') as anon_exec,
         has_function_privilege('authenticated', p.oid, 'EXECUTE') as auth_exec
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef
)
select json_agg(json_build_object(
  'name', proname, 'args', args, 'anon', anon_exec, 'auth', auth_exec,
  'guarded', body ~* $g$${GUARD}$g$
))
from fns
where anon_exec or auth_exec;
`

if (!dbUrl) {
  console.log('SKIPPED: no SUPABASE_DB_URL / --db supplied; live grant surface not measured.')
  process.exit(0)
}

let rows
try {
  const out = execFileSync('psql', [dbUrl, '-tAc', SQL], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] })
  rows = JSON.parse(out.trim() || '[]')
} catch (error) {
  console.log(`SKIPPED: could not reach the database (${String(error.message).split('\n')[0]}).`)
  process.exit(0)
}

const classify = (row) => (row.guarded ? 'guarded' : PUBLIC_BY_DESIGN.has(row.name) ? 'public' : 'suspect')
const classified = rows.map((row) => ({ ...row, verdict: classify(row) }))
const suspects = classified.filter((row) => row.verdict === 'suspect')
const byVerdict = classified.reduce((acc, row) => ({ ...acc, [row.verdict]: (acc[row.verdict] || 0) + 1 }), {})

if (asJson) {
  console.log(JSON.stringify({ total: classified.length, byVerdict, suspects }, null, 2))
} else {
  console.log(`Live SECURITY DEFINER grant surface: ${classified.length} client-callable functions`)
  console.log(`  guarded: ${byVerdict.guarded || 0}`)
  console.log(`  public (by design): ${byVerdict.public || 0}`)
  console.log(`  suspect (needs triage): ${byVerdict.suspect || 0}`)
  if (suspects.length) {
    console.log('\nSuspect functions (client-callable, SECURITY DEFINER, no in-body guard):')
    for (const row of suspects.sort((a, b) => a.name.localeCompare(b.name))) {
      console.log(`  ${row.name}(${row.args})${row.anon ? '  [anon]' : ''}`)
    }
  }
}

if (strict && suspects.length) process.exit(1)
