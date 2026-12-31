import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Contract guard for the public marketing enquiry form.
//
// The form used to insert straight into `leads` as an anonymous caller. That is
// both unsafe (the caller chose the tenant, nothing limited abuse, consent was
// not recorded) and, in production, broken: anon lost INSERT and the policy
// requires a business_id, so every enquiry failed and no lead was ever stored.
//
// These assertions keep the single server-side entry point in place.
const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

const page = read('src/pages/Contact.tsx')
const contact = page
const leadRoute = read('src/pages/LeadCapture.tsx')
const migration = read('supabase/migrations/20261218120000_public_lead_intake.sql')
const adminConsole = read('src/pages/RiverwaysAdmin.tsx')
const leadsPanel = read('src/components/riverways/MarketingLeadsPanel.tsx')
const signup = read('src/pages/Signup.tsx')
const authSecurity = read('src/lib/authSecurity.ts')
const adsGate = read('scripts/ads-gate.mjs')
const failureAlerts = read('supabase/migrations/20261231193000_ads_gate_failure_alerts.sql')
const errorPanelSource = read('src/components/riverways/ActivityPanels.tsx')
const riverwaysActivity = read('src/lib/riverwaysActivity.ts')

describe('authoritative six-criterion Ads Gate', () => {
  it('preserves the required manual evidence IDs and local checks', () => {
    for (const id of ['lead-phone', 'lead-failure', 'live-security', 'own-staff-A', 'own-staff-B', 'isolation-contacts', 'isolation-deals', 'isolation-invoices', 'isolation-products', 'isolation-transactions', 'isolation-staff', 'rate-limit-live', 'buttons', 'journey-run-1', 'journey-run-2', 'journey-ux', 'alert-signup', 'alert-lead', 'alert-payment']) {
      expect(adsGate).toContain(id)
    }
    expect(adsGate).toContain('scripts/check_dead_ui.py')
    expect(adsGate).toContain('scripts/check_silent_catch.mjs')
    expect(adsGate).toContain('scripts/check_unchecked_mutations.mjs')
    expect(adsGate).toContain('vercel-release-identity')
    expect(adsGate).toContain('api.vercel.com/v6/deployments')
  })

  it('expires manual evidence after 24 hours or a release change before interpreting pass/fail', () => {
    expect(adsGate).toMatch(/age >= DAY_MS/)
    expect(adsGate).toMatch(/item\.release !== release/)
    expect(adsGate).toMatch(/result === 'fail'/)
    expect(adsGate).toMatch(/criteria\.every\(item => item\.status === 'PASS'\)/)
  })
})

describe('Ads Gate rate-limit failure mode', () => {
  it('denies attempts when the auth rate-limit check is unavailable or malformed', () => {
    expect(authSecurity).toMatch(/const FAIL_CLOSED: RateLimitVerdict = \{ allowed: false/)
    expect(authSecurity).not.toMatch(/FAIL_OPEN/)
    expect(authSecurity).toMatch(/normalizeRateLimitRows\(data\) \?\? FAIL_CLOSED/)
    expect(authSecurity).toMatch(/return FAIL_CLOSED/)
  })
})

describe('Ads Gate failure visibility', () => {
  it('reports unexpected signup failures without sending personal data', () => {
    expect(signup).toMatch(/log_public_platform_failure/)
    expect(signup).toMatch(/p_event: 'signup'/)
    expect(signup).toMatch(/status === 401 \|\| status === 403 \|\| status >= 500/)
    expect(signup).not.toMatch(/p_email:|p_password:/)
  })

  it('creates a payment-specific incident and schedules the evaluator', () => {
    expect(failureAlerts).toMatch(/payments\.failure_count_5m/)
    expect(failureAlerts).toMatch(/payments\.transaction_failed/)
    expect(failureAlerts).toMatch(/cron\.schedule\(/)
  })

  it('surfaces alerts in the already-authorised Riverways Admin Errors tab', () => {
    const panel = errorPanelSource.slice(
      errorPanelSource.indexOf('export function ErrorsPanel'),
      errorPanelSource.indexOf('/** Area 9')
    )
    expect(panel).toMatch(/setInterval/)
    expect(panel).toMatch(/15000/)
    expect(panel).toMatch(/fetchErrorCenter/)
    expect(panel).not.toMatch(/String\(e\.message\)/)
    expect(riverwaysActivity).toMatch(/if \(error\) throw error/)
    expect(failureAlerts).toMatch(/CREATE OR REPLACE FUNCTION public\.riverways_error_center\(\)/)
    expect(failureAlerts).toMatch(/is_riverways_admin\(\)/)
    const safeErrorCenter = failureAlerts.slice(failureAlerts.indexOf('CREATE OR REPLACE FUNCTION public.riverways_error_center()'))
    expect(safeErrorCenter).toMatch(/source_detail ~/)
    expect(safeErrorCenter).not.toMatch(/message|business_id|affected_business_ids/)
    const overview = failureAlerts.slice(failureAlerts.indexOf('CREATE OR REPLACE FUNCTION public.riverways_admin_overview()'), failureAlerts.indexOf('CREATE OR REPLACE FUNCTION public.riverways_error_center()'))
    expect(overview).not.toMatch(/recent_errors|message|business_id|last_check_status|resolved_at|created_at/)
    expect(overview).toMatch(/'dependencies'/)
    expect(overview).toMatch(/status NOT IN \('ok', 'failed'\)/)
  })
})

describe('public lead capture', () => {
  it('submits through the intake RPC instead of writing the table directly', () => {
    expect(page).toMatch(/supabase\.rpc\('submit_public_lead'/)
    expect(page).not.toMatch(/from\('leads'\)\s*\.insert/)
  })

  it('blocks duplicate submissions before React can rerender', () => {
    expect(page).toMatch(/submittingRef\.current\) return/)
    expect(page).toMatch(/submittingRef\.current = true/)
    expect(page).toMatch(/submittingRef\.current = false/)
  })

  it('uses a Vault-backed HMAC key for public IP rate-limit pseudonyms', () => {
    expect(failureAlerts).toMatch(/vault\.create_secret/)
    expect(failureAlerts).toMatch(/CREATE OR REPLACE FUNCTION public\.public_ip_hmac/)
    expect(failureAlerts).toMatch(/public\.public_ip_hmac\(v_ip\)/)
    expect(failureAlerts).not.toMatch(/MD5\(v_ip\)/)
  })

  it('keeps the real form and submit handler in Contact.tsx for the canonical contact route', () => {
    expect(contact).toMatch(/<form onSubmit=\{handleSubmit\}/)
    expect(contact).toMatch(/const source = sourceProp \|\| 'contact'/)
    expect(contact).toMatch(/'Send Enquiry'/)
    expect(contact).toMatch(/to="\/privacy"/)
    expect(contact).toMatch(/to="\/terms"/)
    expect(contact).not.toMatch(/window\.close|schedule a quick call|personalized demo/)
    expect(leadRoute).toMatch(/<Contact source=\{source \|\| routeSource \|\| 'website'\} onSuccess=\{onSuccess\} \/>/)
  })

  it('uses the public route source when one is supplied', () => {
    expect(leadRoute).toMatch(/useParams/)
    expect(leadRoute).toMatch(/source \|\| routeSource \|\| 'website'/)
  })

  it('never lets the browser choose the destination tenant', () => {
    const payload = page.slice(page.indexOf("rpc('submit_public_lead'"))
    expect(payload.slice(0, payload.indexOf('})'))).not.toMatch(/business_id/)
  })

  it('carries a honeypot the server discards silently', () => {
    expect(page).toMatch(/company_website: honeypot/)
    expect(page).toMatch(/aria-hidden="true"/)
  })

  it('asks for marketing consent explicitly and optionally', () => {
    expect(page).toMatch(/marketing_opt_in: marketingOptIn/)
    expect(page).toMatch(/optional and separate from your enquiry/)
  })

  it('does not claim success before the write is confirmed', () => {
    const fn = page.slice(page.indexOf('const handleSubmit'), page.indexOf('if (submitted)'))
    expect(fn).toMatch(/if \(rpcError\)/)
    expect(fn).toMatch(/result\.ok !== true/)
    // Every error branch returns before the success state is set.
    const firstReturn = fn.indexOf('return')
    expect(firstReturn).toBeGreaterThan(-1)
    expect(fn.indexOf('setSubmitted(true)')).toBeGreaterThan(fn.indexOf('if (rpcError)'))
  })

  it('no longer promises a callback window it cannot keep', () => {
    expect(page).not.toMatch(/within 24 hours/i)
  })
})

describe('public lead intake migration', () => {
  it('exposes exactly one public writer, granted to anon', () => {
    expect(migration).toMatch(/FUNCTION public\.submit_public_lead/)
    expect(migration).toMatch(/GRANT EXECUTE ON FUNCTION public\.submit_public_lead\(JSONB\) TO anon/)
  })

  it('removes anonymous direct writes and keeps authenticated inserts tenant-scoped', () => {
    expect(migration).toMatch(/DROP POLICY IF EXISTS "leads_public_insert"/)
    expect(migration).toMatch(/REVOKE INSERT, UPDATE, DELETE ON TABLE public\.leads FROM anon/)
    expect(migration).toMatch(/business_id IN \(SELECT business_id FROM public\.get_current_staff\(\)\)/)
  })

  it('resolves the destination server-side', () => {
    expect(migration).toMatch(/platform_lead_routing/)
    expect(migration).toMatch(/SELECT destination_business_id/)
    // The payload's own business_id is never read.
    expect(migration).not.toMatch(/p_payload->>'business_id'/)
  })

  it('limits abuse per address and per IP', () => {
    expect(migration).toMatch(/consume_public_form_rate_limit/)
    expect(migration).toMatch(/public_lead_email/)
    expect(migration).toMatch(/public_lead_ip/)
  })

  it('logs only fixed public signup/lead failure events with an IP rate limit', () => {
    expect(migration).toMatch(/log_public_platform_failure/)
    expect(migration).toMatch(/p_event NOT IN \('signup', 'lead_capture'\)/)
    expect(migration).toMatch(/public_platform_failure/)
    expect(migration).toMatch(/GRANT EXECUTE ON FUNCTION public\.log_public_platform_failure\(TEXT, UUID\) TO anon/)
  })

  it('reports unexpected lead submission transport failures to ops', () => {
    expect(page).toMatch(/log_public_platform_failure/)
    expect(page).toMatch(/p_event: 'lead_capture'/)
  })

  it('uses the installed pgcrypto schema for keyed IP pseudonyms', () => {
    expect(migration).toMatch(/SET search_path = public, extensions, pg_temp[\s\S]*ENCODE\(HMAC\(v_ip, v_ip_key, 'sha256'\), 'hex'\)/)
  })

  it('records marketing consent with its text version', () => {
    expect(migration).toMatch(/marketing_consent_events/)
    expect(migration).toMatch(/consent_text_version/)
  })

  it('gives unrouted enquiries a reader and no one else', () => {
    expect(migration).toMatch(/platform_marketing_leads/)
    expect(migration).toMatch(/is_riverways_admin\(\)/)
    expect(migration).toMatch(/business_id IS NULL/)
  })
})

describe('platform lead inbox', () => {
  it('is reachable only from the platform-operator console', () => {
    expect(adminConsole).toMatch(/import MarketingLeadsPanel/)
    expect(adminConsole).toMatch(/tab === 'leads' && <MarketingLeadsPanel \/>/)
    // The console itself refuses to render for a non-operator.
    expect(adminConsole).toMatch(/isRiverwaysAdmin\(\)/)
  })

  it('reads through the gated RPC, never the table', () => {
    expect(leadsPanel).toMatch(/rpc\('platform_marketing_leads'/)
    expect(leadsPanel).not.toMatch(/from\('leads'\)/)
    expect(leadsPanel).not.toMatch(/from\('marketing_consent_events'\)/)
  })

  it('shows an honest error instead of an empty inbox when the RPC is absent', () => {
    expect(leadsPanel).toMatch(/role="alert"/)
    expect(leadsPanel).toMatch(/may not be applied yet/)
    expect(leadsPanel).toMatch(/<th className="pb-3 pr-4">Source<\/th>/)
    expect(leadsPanel).toMatch(/lead\.source/)
  })
})
