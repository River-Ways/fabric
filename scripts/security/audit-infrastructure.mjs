import { execFileSync } from 'node:child_process'
import { promises as dns } from 'node:dns'
import { readFile } from 'node:fs/promises'
import { extname } from 'node:path'
import { cspAllowsOrigin } from '../lib/csp.mjs'
const failures=[],warnings=[]
const tracked=execFileSync('git',['ls-files','-z'],{encoding:'utf8'}).split('\0').filter(Boolean).filter(p=>!p.startsWith('node_modules/')&&!p.startsWith('dist/')&&!p.endsWith('.lock'))
const privateIpv4=/\b(?:10\.(?:\d{1,3}\.){2}\d{1,3}|192\.168\.(?:\d{1,3}\.)\d{1,3}|172\.(?:1[6-9]|2\d|3[0-1])\.(?:\d{1,3}\.)\d{1,3})\b/g
const credentialPatterns=[/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/,new RegExp('(?:sk_(?:live|test)_[A-Za-z0-9]{20,}|'+'AKIA'+'[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,})')]
const debugHostPattern=/https?:\/\/[^\s'"]*(?:all-hands\.dev|localhost(?::\d+)?|127\.0\.0\.1(?::\d+)?)/i
const generatedAssetPattern=/^(?:public\/tesseract\/|.*\.(?:wasm\.js|min\.js))$/i
// Files where a localhost/loopback reference is part of the product contract
// rather than leaked configuration: the auth-origin resolver deliberately keeps
// a dev fallback, the edge functions default their RP/origins for local
// development, and the Lighthouse workflow serves a loopback preview. Each is
// an intentional, reviewed allowance — not a blanket exclusion of the scan.
const developmentReferenceAllowed=/^(?:AGENTS\.md|.*(?:^|\/)(?:tests?|docs?|scripts)\/|.*(?:^|\/)(?:playwright|lighthouserc|vite(?:\.[^.]+)?\.config)\.[^/]*|.*(?:^|\/)(?:package\.json|vitest\.config\.[^/]+|playwright\.config\.[^/]+)|src\/lib\/productionDomain\.ts$|supabase\/functions\/webauthn\/index\.ts$|\.github\/workflows\/launch-performance\.yml$)/i
for(const path of tracked){const ext=extname(path).toLowerCase();if(['.png','.jpg','.jpeg','.gif','.webp','.ico','.woff','.woff2','.ttf','.pdf'].includes(ext))continue;let text;try{text=await readFile(path,'utf8')}catch{continue}if(privateIpv4.test(text)&&!developmentReferenceAllowed.test(path))failures.push(`${path}: private IP literal found`);privateIpv4.lastIndex=0;// The launch-audit source necessarily contains detector signatures and synthetic test fixtures.
// Its detection behavior is covered by dedicated regression tests; do not scan the detector against itself.
if(!generatedAssetPattern.test(path)&&path!=='scripts/security_launch_audit.py')for(const pattern of credentialPatterns)if(pattern.test(text)){failures.push(`${path}: possible credential material found`);break}if(debugHostPattern.test(text)&&!developmentReferenceAllowed.test(path))failures.push(`${path}: development/runtime host reference found`);if(/\.env(?:\.|$)/i.test(path)&&!/\.example(?:\.|$)/i.test(path)){
  if(path!=='.env.production'){
    failures.push(path+': environment file is tracked')
  }else{
    // .env.production contains only public Vite client configuration. Keep
    // the allowlist exact and validate every value; private credentials fail.
    const entries=text.split('\n').map(line=>line.trim()).filter(line=>line&&!line.startsWith('#'))
    const parsed=entries.map(line=>{const i=line.indexOf('=');return i>0?[line.slice(0,i).trim(),line.slice(i+1).trim()]:['','']})
    const allowed=new Set(['VITE_SUPABASE_URL','VITE_SUPABASE_ANON_KEY','VITE_SITE_URL'])
    const names=parsed.map(([name])=>name)
    if(parsed.some(([name,value])=>!allowed.has(name)||!value)||new Set(names).size!==3||names.length!==3){
      failures.push('.env.production: only the three approved public client variables may be tracked')
    }
    const values=Object.fromEntries(parsed)
    try{
      const projectUrl=new URL(values.VITE_SUPABASE_URL||'')
      if(projectUrl.protocol!=='https:'||!projectUrl.hostname.endsWith('.supabase.co')||projectUrl.hostname.slice(0,-12).length<15||projectUrl.pathname!=='/'){
        failures.push('.env.production: VITE_SUPABASE_URL is not a valid Supabase project URL')
      }
    }catch{failures.push('.env.production: VITE_SUPABASE_URL is malformed')}
    const key=values.VITE_SUPABASE_ANON_KEY||''
    if(!key.startsWith('sb_publishable_')&&!key.startsWith('sb_anon_')){
      failures.push('.env.production: VITE_SUPABASE_ANON_KEY is not a recognized public key format')
    }
    if(values.VITE_SITE_URL!=='https://avenize.com')failures.push('.env.production: VITE_SITE_URL must be the canonical public site')
  }
};if(/\.map$/i.test(path))failures.push(`${path}: source map is tracked`)}
const hosts=(process.env.AVENIZE_PUBLIC_HOSTS||'avenize.com,app.avenize.com').split(',').map(v=>v.trim().toLowerCase()).filter(Boolean),allowedHosts=new Set(['avenize.com','app.avenize.com'])
for(const host of hosts){if(!allowedHosts.has(host)){failures.push(`${host}: public hostname is not in the reviewed Avenize DNS inventory`);continue}let resolved=false;try{const addresses=await dns.resolve4(host);resolved=addresses.length>0;for(const address of addresses)if(/^(10\.|127\.|169\.254\.|192\.168\.|172\.(?:1[6-9]|2\d|3[0-1])\.)/.test(address))failures.push(`${host}: resolves to private/link-local address ${address}`)}catch(error){warnings.push(`${host}: A record lookup failed (${error.code||error.message})`)}try{const addresses6=await dns.resolve6(host);resolved ||= addresses6.length>0;for(const address of addresses6)if(/^(fc|fd|fe80:)/i.test(address))failures.push(`${host}: resolves to private/link-local IPv6 address ${address}`)}catch(error){if(!['ENODATA','ENOTFOUND'].includes(error.code))warnings.push(`${host}: AAAA lookup unavailable (${error.code||error.message})`)}try{const cname=await dns.resolveCname(host);for(const target of cname){const normalized=target.replace(/\.$/,'').toLowerCase();try{const targetAddresses=await dns.resolve4(normalized);if(targetAddresses.length)resolved=true}catch(error){failures.push(`${host}: CNAME target ${target} does not resolve (${error.code||error.message})`)}}}catch(error){if(!['ENODATA','ENOTFOUND'].includes(error.code))warnings.push(`${host}: CNAME lookup unavailable (${error.code||error.message})`)}if(!resolved)warnings.push(`${host}: no public A/AAAA resolution observed`)}
const worker=await readFile('cloudflare/worker.ts','utf8').catch(()=>'')
const wrangler=await readFile('wrangler.jsonc','utf8').catch(()=>'')
const vercel=await readFile('vercel.json','utf8').catch(()=>'')
const vercelMetrics=await readFile('api/metrics.js','utf8').catch(()=>'')
const measurementPrivacy=await readFile('api/lib/measurementPrivacy.js','utf8').catch(()=>'')
const headers=['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Cross-Origin-Opener-Policy','Cross-Origin-Resource-Policy','Permissions-Policy','X-Permitted-Cross-Domain-Policies','Content-Security-Policy']
for(const header of headers)if(!worker.includes(`headers.set('${header}'`))failures.push(`cloudflare/worker.ts: required production security header missing: ${header}`)
if(!worker.includes('Cache-Control'))failures.push('cloudflare/worker.ts: cache policy missing')
if(!worker.includes("if (url.protocol !== 'https:')"))failures.push('cloudflare/worker.ts: HTTPS redirect guard missing')
if(!worker.includes('https://${host}${url.pathname}'))failures.push('cloudflare/worker.ts: HTTP requests must redirect to the HTTPS origin')
if(!wrangler.includes('avenize.com')||!wrangler.includes('app.avenize.com'))failures.push('wrangler.jsonc: both production custom domains must be configured')
try{const config=JSON.parse(vercel);if(config.git?.deploymentEnabled?.main!==false)failures.push('vercel.json: Vercel deployment from main must stay disabled (Cloudflare is the production route)');if(config.framework!=='vite'||config.outputDirectory!=='dist')failures.push('vercel.json: Vite dist output contract missing');const headers=config.headers?.flatMap(entry=>entry.headers??[])??[];const csp=headers.find(h=>h.key.toLowerCase()==='content-security-policy')?.value??'';if(!cspAllowsOrigin(csp,'script-src','https://connect.facebook.net'))failures.push('vercel.json: exact Meta Pixel CSP origin missing');if(!cspAllowsOrigin(csp,'script-src','https://www.googletagmanager.com'))failures.push('vercel.json: exact Google tag CSP origin missing');for(const key of ['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options'])if(!headers.some(h=>h.key===key))failures.push('vercel.json: required security header missing: '+key)}catch{failures.push('vercel.json: invalid JSON or missing Vercel configuration')}
if(!vercelMetrics.includes("['accept', 'content-type', 'user-agent']"))failures.push('api/metrics.js: Google gateway must use an explicit request-header allowlist')
if(!measurementPrivacy.includes("new URL(targetPath, 'https://fps.goog')")||!measurementPrivacy.includes('DIRECT_IDENTITY_PARAM'))failures.push('api/lib/measurementPrivacy.js: fixed upstream and identity sanitization contract missing')
console.log(`Infrastructure audit: ${tracked.length} tracked text files inspected; ${hosts.length} reviewed public hosts checked.`);for(const warning of warnings)console.warn(`WARN: ${warning}`);if(failures.length){console.error(`FAILED: ${failures.length} infrastructure security finding(s)`);for(const failure of failures)console.error(`FAIL: ${failure}`);process.exit(1)}console.log('PASS: infrastructure security audit completed.')
