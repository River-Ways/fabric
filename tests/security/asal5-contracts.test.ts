import { describe, expect, it } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'

const read = (p: string) => fs.readFileSync(p, 'utf8')

/** Read every file directly inside a directory (never a subdirectory). */
const readDirFiles = (dir: string) =>
  fs
    .readdirSync(dir)
    .filter((f) => fs.statSync(path.join(dir, f)).isFile())
    .map((f) => read(path.join(dir, f)))
    .join('\n')

describe('ASAL-5 repository security contracts', () => {
  it('has no executable inline browser bootstrap or inline style in the root document', () => {
    const html = read('index.html')
    expect(html).not.toMatch(/<style[\s>]/i)
    // An inline script is one with neither a src attribute nor an ld+json type.
    // A plain <script src="..."> is external and is not an inline-bootstrap risk.
    expect(html).not.toMatch(
      /<script(?![^>]*\bsrc=)(?![^>]*type=["']application\/ld\+json["'])[^>]*>[\s\S]*?<\/script>/i,
    )
  })

  it('does not write browser cookies from application source', () => {
    const files = ['src/main.tsx','src/App.tsx','src/lib/supabase.ts']
    for (const file of files) if (fs.existsSync(file)) expect(read(file)).not.toMatch(/document\.cookie\s*=/)
  })

  it('does not expose private provider secrets through client source', () => {
    const source = readDirFiles('src/lib')
    for (const name of ['SUPABASE_SERVICE_ROLE_KEY','PAYSTACK_SECRET_KEY','RESEND_API_KEY','OPENAI_API_KEY','PADDLE_API_KEY']) {
      expect(source).not.toContain('import.meta.env.' + name)
    }
  })

  it('uses strict executable-script CSP', () => {
    // vercel.json no longer serves production (the Worker owns security headers),
    // so it is only asserted when it still declares a CSP.
    const vercel = read('vercel.json')
    if (vercel.includes('script-src')) expect(vercel).not.toMatch(/script-src[^;]*unsafe-inline/)

    // Assert the script-src DIRECTIVE only. The worker sets a full policy on one
    // line, so a loose [^\n]* would also capture style-src-attr 'unsafe-inline',
    // which is a style directive and not an executable-script weakening.
    const worker = read('cloudflare/worker.ts')
    const scriptSrc = worker.match(/script-src([^;]*)/)?.[1] ?? ''
    expect(scriptSrc).not.toContain('unsafe-inline')
    expect(scriptSrc).not.toContain('unsafe-eval')
  })

  it('keeps the payment-plan mapping service-only and meeting captures private/bounded', () => {
    const migration = fs.readdirSync('supabase/migrations').find(f => f.includes('asal5_security_surface'))
    expect(migration).toBeTruthy()
    const sql = read('supabase/migrations/' + migration)
    expect(sql).toContain('paystack_plan_mappings')
    expect(sql).toContain('USING (false)')
    expect(sql).toContain("WHERE id='meeting-captures'")
    expect(sql).toContain('52428800')
  })

  it('has AI execution security constitution and authorization boundary documentation', () => {
    expect(read('docs/security/AI_SECURITY_CONSTITUTION.md')).toContain('never an authorization mechanism')
    const threat = read('docs/security/THREAT_MODEL_ASAL5.md')
    expect(threat).toContain('cross-tenant access')
    expect(threat).toContain('payment')
  })

  it('keeps SECURITY DEFINER inventory and attack matrix in the repository', () => {
    expect(read('supabase/security/SECURITY_DEFINER_INVENTORY.md')).toContain('SECURITY DEFINER')
    expect(read('supabase/security/RPC_ATTACK_MATRIX.md')).toContain('SECURITY DEFINER')
  })


  it('limits the Android exported surface to the launcher and allowlisted callbacks', () => {
    const manifest = read('android/app/src/main/AndroidManifest.xml')
    expect(manifest).toContain('android:allowBackup="false"')

    const activities = [...manifest.matchAll(/<activity\\b([\\s\\S]*?)<\\/activity>/g)]
    expect(activities).toHaveLength(1)
    const activity = activities[0][1]
    expect(activity).toContain('android:name=".MainActivity"')
    expect(activity).toContain('android:exported="true"')

    const filters = activity.match(/<intent-filter>[\\s\\S]*?<\\/intent-filter>/g) ?? []
    expect(filters).toHaveLength(3)
    expect(filters[0]).toContain('android.intent.action.MAIN')
    expect(filters[0]).toContain('android.intent.category.LAUNCHER')
    expect(filters[1]).toContain('android:scheme="com.avenize.app"')
    expect(filters[1]).toContain('android:host="auth"')
    expect(filters[1]).toContain('android:pathPrefix="/callback"')
    expect(filters[2]).toContain('android:scheme="com.avenize.app"')
    expect(filters[2]).toContain('android:host="checkout"')
    expect(filters[2]).toContain('android:pathPrefix="/return"')
    expect(manifest).toMatch(/android:name="androidx\\.core\\.content\\.FileProvider"[\\s\\S]*?android:exported="false"/)
    expect(manifest).not.toMatch(/<(?:service|receiver|provider)\\b[^>]*android:exported="true"/)
  })
})
