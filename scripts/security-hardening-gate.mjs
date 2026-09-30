#!/usr/bin/env node
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join, relative, extname } from 'node:path'

const ROOT=process.cwd(), failures=[], warnings=[]
const SKIP=new Set(['node_modules','.git','dist','coverage','playwright-report','test-results','android','ios'])
function walk(dir){const out=[];for(const e of readdirSync(dir)){if(SKIP.has(e))continue;const f=join(dir,e),s=statSync(f);if(s.isDirectory())out.push(...walk(f));else if(['.ts','.tsx','.js','.jsx','.mjs','.json'].includes(extname(f)))out.push(f)}return out}
const files=walk(ROOT).filter(f=>!relative(ROOT,f).startsWith('mobile/'))

for(const file of files){
  const rel=relative(ROOT,file); if(rel.includes('package-lock.json')||rel.includes('deno.lock'))continue
  const src=readFileSync(file,'utf8')
  for(const m of src.matchAll(/import\.meta\.env\.VITE_([A-Z0-9_]+)/g)){
    const n=m[1]
    if(/(SECRET|PRIVATE|PASSWORD|SERVICE_ROLE|API_KEY|TOKEN)/i.test(n)&&!/ANON_KEY|PUBLIC|CLIENT_TOKEN|PIXEL_ID|GIT_SHA|SENTRY_DSN/i.test(n)) failures.push('browser-exposed secret-shaped env var VITE_'+n+' in '+rel)
  }
  if(!rel.startsWith('scripts/') && /\bdocument\.cookie\b/.test(src)) failures.push('document.cookie usage found in '+rel)
}
const vercel=readFileSync(join(ROOT,'vercel.json'),'utf8'), worker=readFileSync(join(ROOT,'cloudflare/worker.ts'),'utf8')
for(const h of ['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Permissions-Policy','Content-Security-Policy']){if(!vercel.includes(h))failures.push('missing '+h+' in vercel.json');if(!worker.includes(h))failures.push('missing '+h+' in cloudflare/worker.ts')}
if(!/max-age=\d+/.test(vercel)||!/includeSubDomains/.test(vercel))failures.push('HSTS contract incomplete in vercel.json')
const tracker=readFileSync(join(ROOT,'src/lib/eventTracker.ts'),'utf8')
if(/Math\.random\s*\(/.test(tracker))failures.push('session/event identifier still uses Math.random()')
for(const f of ['package.json','package-lock.json'])try{readFileSync(join(ROOT,f),'utf8')}catch{failures.push('missing '+f)}
const pkg=JSON.parse(readFileSync(join(ROOT,'package.json'),'utf8'))
if(!pkg.scripts?.['avenize:security-audit'])warnings.push('avenize:security-audit script missing')
if(failures.length){console.error('Security hardening gate FAILED');for(const x of failures)console.error('  ✗ '+x);process.exit(1)}
console.log('Security hardening gate PASS'+(warnings.length?' with '+warnings.length+' warning(s)':''))
for(const x of warnings)console.warn('  ! '+x)
