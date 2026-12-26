import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'

const migration = await readFile(new URL('../../supabase/migrations/20261226190000_platform_growth_workspace.sql', import.meta.url), 'utf8')
const page = await readFile(new URL('../../src/pages/PlatformGrowthOS.tsx', import.meta.url), 'utf8')
const app = await readFile(new URL('../../src/App.tsx', import.meta.url), 'utf8')

test('corporate growth records are separate from tenant business records', () => {
  assert.match(migration, /create table if not exists public\.platform_growth_campaigns/i)
  assert.match(migration, /create table if not exists public\.platform_growth_assets/i)
  assert.doesNotMatch(migration, /business_id\s+uuid/i)
  assert.match(page, /platform_growth_campaigns/)
  assert.match(page, /platform_growth_assets/)
  assert.doesNotMatch(page, /\.from\(['"](?:leads|contacts|deals|email_contacts|email_campaigns|social_posts)['"]\)/)
})

test('both corporate tables enable RLS and restrict every CRUD policy to platform admins', () => {
  for (const table of ['platform_growth_campaigns', 'platform_growth_assets']) {
    assert.match(migration, new RegExp(`alter table public\\.${table} enable row level security`, 'i'))
    for (const action of ['select', 'insert', 'update', 'delete']) {
      assert.match(migration, new RegExp(`create policy ${table}_${action}[\\s\\S]*?for ${action}[\\s\\S]*?public\\.is_platform_admin\\(\\)`, 'i'))
    }
  }
  assert.match(migration, /revoke all on table public\.platform_growth_campaigns from public, anon/i)
  assert.match(migration, /revoke all on table public\.platform_growth_assets from public, anon/i)
})

test('campaign and asset creation bind authorship to the authenticated identity', () => {
  assert.match(migration, /with check \(public\.is_platform_admin\(\) and created_by = auth\.uid\(\)\)/i)
  assert.match(migration, /prevent_platform_growth_creator_change/i)
  assert.match(migration, /new\.created_by is distinct from old\.created_by/i)
  assert.match(migration, /new\.updated_by := auth\.uid\(\)/i)
})

test('workspace access RPC is authenticated-only and server-side', () => {
  assert.match(migration, /create or replace function public\.platform_growth_workspace_access\(\)[\s\S]*?security definer[\s\S]*?set search_path = ''[\s\S]*?public\.is_platform_admin\(\)/i)
  assert.match(migration, /revoke all on function public\.platform_growth_workspace_access\(\) from public, anon/i)
  assert.match(migration, /grant execute on function public\.platform_growth_workspace_access\(\) to authenticated/i)
  assert.match(page, /supabase\.rpc\('platform_growth_workspace_access'\)/)
})

test('assets cannot target external destinations or trigger external publishing', () => {
  assert.ok(migration.includes(String.raw`destination_url ~ '^https://(www\.)?avenize\.com`))
  assert.ok(migration.includes(String.raw`destination_url ~ '^https://app\.avenize\.com`))
  assert.match(migration, /\(:443\)\?/)
  assert.match(page, /draft asset counts reflect the selected campaign/)
  assert.match(page, /acquisition attribution, leads, conversions and retention are not yet connected/i)
  assert.match(page, /No content has been published or sent/)
  assert.match(page, /Approval does not publish content/)
  assert.doesNotMatch(page, /send-email|publish-post|oauth|access_token/i)
})

test('corporate workspace is exposed only on the authenticated platform route', () => {
  assert.match(app, /const PlatformGrowthOS = lazy\(\(\) => import\('\.\/pages\/PlatformGrowthOS'\)\)/)
  assert.match(app, /path="\/platform-growth" element=\{guarded\(<RequirePlatformSession><PlatformGrowthOS \/><\/RequirePlatformSession>\)\}/)
  assert.match(app, /function RequirePlatformSession[\s\S]*?if \(!session\)/)
  assert.match(app, /function RequirePlatformSession[\s\S]*?<MfaGate>/)
})
