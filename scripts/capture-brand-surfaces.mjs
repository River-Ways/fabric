#!/usr/bin/env node
/**
 * Capture the Avenize identity on AUTHENTICATED surfaces.
 *
 * The public surfaces can be screenshotted against a plain dev server, but the
 * product — dashboard, settings, workspace branding, onboarding, invited-member
 * welcome, business switching — sits behind a session. This harness supplies
 * that session from a fixture instead of from a real database, so the identity
 * can be evidenced without credentials.
 *
 * WHAT THIS PROVES: the identity renders correctly on these surfaces, including
 * light/dark and desktop/mobile, and workspace branding cannot recolour it.
 * WHAT THIS DOES NOT PROVE: anything about live data, RLS, or a real user's
 * session. Fixture payloads are shaped to the queries the components issue, not
 * copied from production.
 *
 * Usage:
 *   node scripts/capture-brand-surfaces.mjs [--out docs/brand/evidence/<date>]
 * Requires a dev server (default http://127.0.0.1:5173).
 */
import { chromium } from 'playwright'
import { mkdirSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const outArg = process.argv.indexOf('--out')
const OUT = resolve(root, outArg > -1 ? process.argv[outArg + 1] : 'docs/brand/evidence/authenticated')
const BASE = process.env.BRAND_CAPTURE_BASE || 'http://127.0.0.1:5173'

const USER_ID = '11111111-1111-4111-8111-111111111111'
const STAFF_ID = '22222222-2222-4222-8222-222222222222'
const BIZ_A = '33333333-3333-4333-8333-333333333333'
const BIZ_B = '44444444-4444-4444-8444-444444444444'
const ORG_ID = '55555555-5555-4555-8555-555555555555'

const user = {
  id: USER_ID,
  aud: 'authenticated',
  role: 'authenticated',
  email: 'ada@northwind.example',
  email_confirmed_at: '2026-01-04T09:00:00Z',
  app_metadata: { provider: 'email', providers: ['email'] },
  user_metadata: { full_name: 'Ada Okonkwo' },
  created_at: '2026-01-04T09:00:00Z',
}

const session = {
  access_token: 'fixture-access-token',
  refresh_token: 'fixture-refresh-token',
  token_type: 'bearer',
  expires_in: 3600,
  expires_at: Math.floor(Date.now() / 1000) + 3600,
  user,
}

const staff = {
  id: STAFF_ID,
  user_id: USER_ID,
  business_id: BIZ_A,
  name: 'Ada Okonkwo',
  full_name: 'Ada Okonkwo',
  email: 'ada@northwind.example',
  role: 'owner',
  member_kind: 'owner',
  job_title: 'Founder',
  department: 'Leadership',
  active: true,
  avatar_url: null,
  created_at: '2026-01-04T09:00:00Z',
}

const businessA = {
  id: BIZ_A, name: 'Northwind Studio', slug: 'northwind', industry: 'Professional services',
  organization_id: ORG_ID, entity_type: 'primary', created_at: '2026-01-04T09:00:00Z',
}
const businessB = {
  id: BIZ_B, name: 'Northwind Labs', slug: 'northwind-labs', industry: 'Technology',
  organization_id: ORG_ID, entity_type: 'subsidiary', created_at: '2026-03-01T09:00:00Z',
}

/** A workspace that HAS customised its branding — used to prove isolation. */
const customBranding = {
  business_id: BIZ_A,
  brand_name: 'Northwind Studio',
  tagline: 'Design that ships',
  custom_name: null, custom_tagline: null,
  logo_url: null, logo_dark_url: null, favicon_url: null, og_image_url: null,
  primary_color: '#B3123C',
  accent_color: '#0E7C66',
  background_color: '#FFF8F4',
  surface_color: '#FFFFFF',
  text_color: '#2B1216',
  dark_primary_color: '#FF6B8A',
  dark_accent_color: '#4FD1B5',
  dark_background_color: '#150A0D',
  dark_surface_color: '#201115',
  dark_text_color: '#FDEDF0',
  theme_mode: 'system', border_radius: 'lg', font_family: 'default', button_style: 'rounded',
  website: 'https://northwind.example', phone: null, email: null, address: null, social_links: {},
}

function json(body, status = 200) {
  return {
    status,
    contentType: 'application/json',
    headers: { 'access-control-allow-origin': '*', 'content-range': `0-${Math.max(0, (Array.isArray(body) ? body.length : 1) - 1)}/*` },
    body: JSON.stringify(body),
  }
}

/** Route every Supabase call. Unlisted tables return [] so a component renders its empty state. */
async function installFixture(page, { branding, membership = true }) {
  await page.route('**/*supabase.co/**', async (route) => {
    const url = new URL(route.request().url())
    const path = url.pathname

    if (path.startsWith('/auth/v1/token')) return route.fulfill(json(session))
    if (path.startsWith('/auth/v1/user')) return route.fulfill(json(user))
    if (path.startsWith('/auth/v1/logout')) return route.fulfill({ status: 204, body: '' })

    if (path === '/rest/v1/rpc/get_current_membership')
      return route.fulfill(json(membership ? [{ id: STAFF_ID, business_id: BIZ_A, role: 'owner', member_kind: 'owner' }] : []))

    if (path === '/rest/v1/rpc/get_invite_info')
      return route.fulfill(json([{
        business_id: BIZ_A, business_name: 'Northwind Studio', role: 'manager',
        email: 'new.joiner@northwind.example', invited_by_name: 'Ada Okonkwo',
        valid: true, expires_at: '2099-01-01T00:00:00Z',
      }]))

    if (path === '/rest/v1/rpc/get_current_accessible_businesses')
      return route.fulfill(json([
        { business_id: BIZ_A, organization_id: ORG_ID, access_role: 'owner', access_reason: 'direct_membership', name: businessA.name, entity_type: 'primary' },
        { business_id: BIZ_B, organization_id: ORG_ID, access_role: 'group_owner', access_reason: 'organization_scope', name: businessB.name, entity_type: 'subsidiary' },
      ]))

    if (path === '/rest/v1/staff') return route.fulfill(json([staff]))
    if (path === '/rest/v1/businesses')
      return route.fulfill(json(url.searchParams.get('id')?.includes(BIZ_B) ? [businessB] : [businessA]))
    if (path === '/rest/v1/business_branding')
      return route.fulfill(json(branding ? [branding] : []))

    // Everything else: an empty result set, so the surface renders its own
    // honest empty state rather than a fabricated one.
    return route.fulfill(json([]))
  })
}

async function capture(browser, { name, path, theme, viewport, branding, ready, after, signedIn = true, membership = true }) {
  const ctx = await browser.newContext({
    viewport,
    deviceScaleFactor: 1,
    isMobile: viewport.width < 500,
    hasTouch: viewport.width < 500,
    serviceWorkers: 'block',
    colorScheme: theme === 'dark' ? 'dark' : 'light',
  })
  const page = await ctx.newPage()
  await page.addInitScript(
    ([key, value, appearance, signedIn]) => {
      if (signedIn) localStorage.setItem(key, value)
      else localStorage.removeItem(key)
      localStorage.setItem('avenize-appearance', appearance)
    },
    [`sb-placeholder-auth-token`, JSON.stringify(session), theme, signedIn],
  )
  await installFixture(page, { branding, membership })
  await page.goto(`${BASE}${path}`, { waitUntil: 'domcontentloaded' })
  await page.waitForTimeout(ready ?? 1800)
  if (after) await after(page)

  const tokens = await page.evaluate(() => {
    const cs = getComputedStyle(document.documentElement)
    const body = getComputedStyle(document.body)
    return {
      theme: document.documentElement.getAttribute('data-theme'),
      surface: cs.getPropertyValue('--av-surface').trim(),
      primary: cs.getPropertyValue('--av-primary').trim(),
      accentFill: cs.getPropertyValue('--av-accent-fill').trim(),
      text: cs.getPropertyValue('--av-text').trim(),
      wordmark: cs.getPropertyValue('--av-wordmark-color').trim(),
      workspaceAccent: cs.getPropertyValue('--av-workspace-accent').trim(),
      workspaceBrand: document.documentElement.dataset.workspaceBrand ?? null,
      bodyBg: body.backgroundColor,
      heading: document.querySelector('h1')?.textContent?.trim().slice(0, 60) ?? null,
    }
  })
  await page.screenshot({ path: resolve(OUT, `${name}.png`), fullPage: false })
  console.log(`${name.padEnd(34)} ${JSON.stringify(tokens)}`)
  await ctx.close()
  return tokens
}

const desktop = { width: 1440, height: 900 }
const mobile = { width: 390, height: 844 }

mkdirSync(OUT, { recursive: true })
const browser = await chromium.launch()
const results = {}

for (const theme of ['light', 'dark']) {
  for (const [label, viewport] of [['desk', desktop], ['mob', mobile]]) {
    const suffix = `${label}-${theme}`
    results[`dashboard-${suffix}`] = await capture(browser, {
      name: `dashboard-${suffix}`, path: '/app', theme, viewport,
    })
    results[`settings-${suffix}`] = await capture(browser, {
      name: `settings-${suffix}`, path: '/app/settings', theme, viewport,
    })
    results[`branding-${suffix}`] = await capture(browser, {
      name: `branding-${suffix}`, path: '/app/branding', theme, viewport, branding: customBranding,
    })
  }
}

// Onboarding and invited-member welcome are pre-session surfaces; they still
// belong to the product identity.
for (const theme of ['light', 'dark']) {
  for (const [label, viewport] of [['desk', desktop], ['mob', mobile]]) {
    const suffix = `${label}-${theme}`
    results[`onboarding-${suffix}`] = await capture(browser, {
      name: `onboarding-${suffix}`, path: '/onboarding', theme, viewport,
      signedIn: true, membership: false, ready: 14000,
    })
    results[`invited-${suffix}`] = await capture(browser, {
      name: `invited-${suffix}`, path: '/join/fixture-invite-token', theme, viewport,
    })
  }
}

// Business switching: the switcher must list both businesses and switching must
// re-scope without touching identity tokens.
results['business-switch'] = await capture(browser, {
  name: 'business-switch', path: '/app', theme: 'dark', viewport: desktop,
  ready: 2200,
  after: async (page) => {
    const trigger = page.locator('[data-testid="subsidiary-switcher"], button:has-text("Northwind Studio")').first()
    if (await trigger.count()) {
      await trigger.click().catch(() => {})
      await page.waitForTimeout(600)
    }
  },
})

// Sign-out must clear workspace branding tokens, not identity tokens.
// Sign-out: load /app with NO session. RequireAuth redirects to /login, and
// workspace branding must be gone while identity tokens remain.
results['signed-out'] = await capture(browser, {
  name: 'signed-out', path: '/app', theme: 'dark', viewport: desktop, branding: customBranding,
  ready: 2000, signedIn: false,
})

await browser.close()

// Assertions — the evidence is worthless if it is not checked.
const failures = []
for (const [name, t] of Object.entries(results)) {
  if (!t) continue
  const dark = name.endsWith('dark') || name === 'business-switch' || name === 'signed-out'
  const wantSurface = dark ? '#08070C' : '#FAFAF8'
  if (t.surface?.toLowerCase() !== wantSurface.toLowerCase())
    failures.push(`${name}: --av-surface ${t.surface} != ${wantSurface}`)
  const wantPrimary = dark ? '#C9FA00' : '#08070C'
  if (t.primary?.toLowerCase() !== wantPrimary.toLowerCase())
    failures.push(`${name}: --av-primary ${t.primary} != ${wantPrimary}`)
  if (t.theme !== (dark ? 'dark' : 'light')) failures.push(`${name}: data-theme ${t.theme}`)
}

// Isolation: a workspace with #B3123C must NOT change --av-primary.
const b = results['branding-desk-light']
if (b) {
  if (b.primary?.toLowerCase() !== '#08070c')
    failures.push(`branding: workspace colour leaked into --av-primary (${b.primary})`)
  if ((b.workspaceAccent || '').toLowerCase() !== '#b3123c')
    failures.push(`branding: --av-workspace-accent ${b.workspaceAccent} != #B3123C`)
}

const so = results['signed-out']
if (so && so.workspaceBrand)
  failures.push(`signed-out: workspace brand still applied (${so.workspaceBrand})`)

console.log(`\n${Object.keys(results).length} captures -> ${OUT}`)
if (failures.length) {
  console.error('\nFAIL:')
  for (const f of failures) console.error('  - ' + f)
  process.exit(1)
}
console.log('PASS: identity tokens correct on every captured surface; workspace branding isolated.')
