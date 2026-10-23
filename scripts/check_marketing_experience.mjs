#!/usr/bin/env node
/**
 * Source and output checks for the Obsidian/Lime Avenize marketing experience.
 * Cheap/offline: no network, payments, credentials or test fixture database.
 */
import { existsSync, readFileSync } from 'node:fs'
const read = p => readFileSync(p, 'utf8')
const home = read('public/marketing/index.html')
const normalize = read('scripts/normalize-marketing-shells.mjs')
const marketingCSS = read('public/marketing-experience.css')
const appCSS = read('src/styles/avenize-marketing-experience.css')
const login = read('src/pages/Login.tsx')
const signup = read('src/pages/Signup.tsx')
const entry = read('src/styles/avenize.css')
const source = read('src/components/MarketingFooter.tsx')
const tests = [
  ['homepage carries canonical source logo', home.includes('src="/logo.svg"')],
  ['homepage SEO title identifies Business OS category', home.includes('Business Operating System for CRM, Finance & Teams')],
  ['homepage links its standalone marketing stylesheet', home.includes('href="/marketing-experience.css"')],
  ['homepage has accessible mobile details and a skip link', home.includes('class="av-marketing-menu home-mobile-nav"') && home.includes('href="#main-content"') && home.includes('id="main-content"')],
  ['homepage leads with connected business value', home.includes('Run your business.') && home.includes('With everything connected.') && home.includes('Customers & CRM')],
  ['homepage contains no invented trust metrics', !/trusted by (?:\d|thousands|millions)|\d+[kK]\+? customers/i.test(home)],
  ['homepage retains two meaningful conversion paths', home.includes('href="/signup"') && home.includes('href="/features/crm"')],
  ['shared marketing shell includes canonical logo', normalize.includes('src="/logo.svg"') && normalize.includes('class="av-marketing-menu"')],
  ['marketing build normalizer installs a conversion CTA', normalize.includes('av-campaign-cta-title') && normalize.includes('href="/signup"')],
  ['marketing normalizer respects existing anchors', normalize.includes('Preserve existing main IDs') && normalize.includes('main-content')],
  ['marketing stylesheet includes responsive navigation', marketingCSS.includes('@media(max-width:850px)') && marketingCSS.includes('av-marketing-menu')],
  ['marketing stylesheet supports keyboard navigation', marketingCSS.includes(':focus-visible') && marketingCSS.includes('av-marketing-skip:focus')],
  ['marketing self-hosts canonical font', marketingCSS.includes('@font-face') && marketingCSS.includes('hanken-grotesk-latin-wght-normal.woff2') && normalize.includes('await copyFile(path.join(fontDir, fileName)')],
  ['homepage and public routes use canonical favicon', home.includes('href="/favicon.svg"') && normalize.includes('href="/favicon.svg"')],
  ['signup does not load third-party stock images', !signup.includes('images.pexels.com') && signup.includes('av-signup-story')],
  ['login shares first-party card styling', login.includes('av-login-card') && login.includes('av-login-eyebrow')],
  ['app stylesheet imported after canonical layers', entry.includes('@import "./avenize-marketing-experience.css"')],
  ['app shell branding remains scoped and tenant-safe', appCSS.includes('.av-app-shell .av-shell-sidebar') && !appCSS.includes('branding.logo_url')],
  ['react public footer uses inverse lime logo', source.includes('variant="inverse"') && source.includes('bg-[#0B0F0D]')],
]
let failed=0
for(const [name,ok] of tests) {
  console.log(`${ok?'PASS':'FAIL'} marketing: ${name}`)
  if (!ok) failed++
}
if (existsSync('dist/features')) {
  const required = ['dist/pricing/index.html','dist/features/crm/index.html','dist/security/index.html']
  for (const file of required) {
    if (!existsSync(file)) { console.error('FAIL missing built marketing route',file);failed++;continue }
    const html=read(file)
    for(const frag of ['id="main-content"','marketing-experience.css','src="/logo.svg"','av-campaign-cta-title']) {
      if(!html.includes(frag)) {console.error('FAIL marketing built route',file,'missing',frag);failed++}
    }
  }
}
if(failed) {console.error(`Marketing gate: ${failed} failure(s)`);process.exitCode=1}
else console.log('PASS marketing experience contract')
