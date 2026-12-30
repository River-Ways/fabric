import { execFileSync } from 'node:child_process'
import { promises as dns } from 'node:dns'
import { readFile } from 'node:fs/promises'
import { extname } from 'node:path'
const failures=[],warnings=[]
const tracked=execFileSync('git',['ls-files','-z'],{encoding:'utf8'}).split('\0').filter(Boolean).filter(p=>!p.startsWith('node_modules/')&&!p.startsWith('dist/')&&!p.endsWith('.lock'))
const privateIpv4=/\b(?:10\.(?:\d{1,3}\.){2}\d{1,3}|192\.168\.(?:\d{1,3}\.)\d{1,3}|172\.(?:1[6-9]|2\d|3[0-1])\.(?:\d{1,3}\.)\d{1,3})\b/g
const credentialPatterns=[/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/,/(?:sk_(?:live|test)_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,})/]
const debugHostPattern=/https?:\/\/[^\s'"]*(?:all-hands\.dev|localhost(?::\d+)?|127\.0\.0\.1(?::\d+)?)/i
const generatedAssetPattern=/^(?:public\/tesseract\/|.*\.(?:wasm\.js|min\.js))$/i
// Files where a localhost/loopback reference is part of the product contract
// rather than leaked configuration: the auth-origin resolver deliberately keeps
// a dev fallback, the edge functions default their RP/origins for local
// development, and the Lighthouse workflow serves a loopback preview. Each is
// an intentional, reviewed allowance — not a blanket exclusion of the scan.
const developmentReferenceAllowed=/^(?:AGENTS\.md|.*(?:^|\/)(?:tests?|docs?|scripts)\/|.*(?:^|\/)(?:playwright|lighthouserc|vite(?:\.[^.]+)?\.config)\.[^/]*|.*(?:^|\/)(?:package\.json|vitest\.config\.[^/]+|playwright\.config\.[^/]+)|src\/lib\/productionDomain\.ts$|supabase\/functions\/webauthn\/index\.ts$|\.github\/workflows\/launch-performance\.yml$)/i
for(const path of tracked){const ext=extname(path).toLowerCase();if(['.png','.jpg','.jpeg','.gif','.webp','.ico','.woff','.woff2','.ttf','.pdf'].includes(ext))continue;let text;try{text=await readFile(path,'utf8')}catch{continue}if(privateIpv4.test(text)&&!developmentReferenceAllowed.test(path))failures.push(`${path}: private IP literal found`);privateIpv4.lastIndex=0;if(!generatedAssetPattern.test(path))for(const pattern of credentialPatterns)if(pattern.test(text)){failures.push(`${path}: possible credential material found`);break}if(debugHostPattern.test(text)&&!developmentReferenceAllowed.test(path))failures.push(`${path}: development/runtime host reference found`);if(/\.env(?:\.|$)/i.test(path)&&!/\.example(?:\.|$)/i.test(path))failures.push(`${path}: environment file is tracked`);if(/\.map$/i.test(path))failures.push(`${path}: source map is tracked`)}
const hosts=(process.env.AVENIZE_PUBLIC_HOSTS||'avenize.com,app.avenize.com,avenize.riverwayse.com').split(',').map(v=>v.trim().toLowerCase()).filter(Boolean),allowedHosts=new Set(['avenize.com','app.avenize.com','avenize.riverwayse.com'])
for(const host of hosts){if(!allowedHosts.has(host)){failures.push(`${host}: public hostname is not in the reviewed Avenize DNS inventory`);continue}let resolved=false;try{const addresses=await dns.resolve4(host);resolved=addresses.length>0;for(const address of addresses)if(/^(10\.|127\.|169\.254\.|192\.168\.|172\.(?:1[6-9]|2\d|3[0-1])\.)/.test(address))failures.push(`${host}: resolves to private/link-local address ${address}`)}catch(error){warnings.push(`${host}: A record lookup failed (${error.code||error.message})`)}try{const addresses6=await dns.resolve6(host);resolved ||= addresses6.length>0;for(const address of addresses6)if(/^(fc|fd|fe80:)/i.test(address))failures.push(`${host}: resolves to private/link-local IPv6 address ${address}`)}catch(error){if(!['ENODATA','ENOTFOUND'].includes(error.code))warnings.push(`${host}: AAAA lookup unavailable (${error.code||error.message})`)}try{const cname=await dns.resolveCname(host);for(const target of cname){const normalized=target.replace(/\.$/,'').toLowerCase();try{const targetAddresses=await dns.resolve4(normalized);if(targetAddresses.length)resolved=true}catch(error){failures.push(`${host}: CNAME target ${target} does not resolve (${error.code||error.message})`)}}}catch(error){if(!['ENODATA','ENOTFOUND'].includes(error.code))warnings.push(`${host}: CNAME lookup unavailable (${error.code||error.message})`)}if(!resolved)warnings.push(`${host}: no public A/AAAA resolution observed`)}
const worker=await readFile('cloudflare/worker.ts','utf8').catch(()=>'')
const wrangler=await readFile('wrangler.jsonc','utf8').catch(()=>'')
const vercel=await readFile('vercel.json','utf8').catch(()=>'')
const packageText=await readFile('package.json','utf8').catch(()=>'')
const productionGuard=await readFile('scripts/guarded-vercel-production-deploy.mjs','utf8').catch(()=>'')
const headers=['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Cross-Origin-Opener-Policy','Cross-Origin-Resource-Policy','Permissions-Policy','X-Permitted-Cross-Domain-Policies','Content-Security-Policy']
for(const header of headers)if(!worker.includes(`headers.set('${header}'`))failures.push(`cloudflare/worker.ts: required production security header missing: ${header}`)
if(!worker.includes('Cache-Control'))failures.push('cloudflare/worker.ts: legacy cache policy missing')
if(!worker.includes('https://connect.facebook.net'))failures.push('cloudflare/worker.ts: legacy CSP must allow the Meta Pixel script origin')
if(!worker.includes("if (url.protocol !== 'https:')"))failures.push('cloudflare/worker.ts: HTTPS redirect guard missing')
if(!worker.includes('https://${host}${url.pathname}'))failures.push('cloudflare/worker.ts: HTTP requests must redirect to the HTTPS origin')
if(!wrangler.includes('avenize.com')||!wrangler.includes('app.avenize.com'))failures.push('wrangler.jsonc: both production custom domains must remain configured for legacy rollback')
let vercelConfig=null;let packageConfig=null
try{vercelConfig=JSON.parse(vercel)}catch{failures.push('vercel.json: deployment configuration must be valid JSON')}
try{packageConfig=JSON.parse(packageText)}catch{failures.push('package.json: deployment scripts must be valid JSON')}
const deploymentEnabled=vercelConfig?.git?.deploymentEnabled
const productionGitDisabled=deploymentEnabled===false||(deploymentEnabled&&typeof deploymentEnabled==='object'&&deploymentEnabled.main===false)
if(!productionGitDisabled)failures.push('vercel.json: automatic Production deployment from main must remain disabled')
if(packageConfig?.scripts?.deploy!=='npm run deploy:vercel:preview')failures.push('package.json: default deploy command must target Vercel Preview')
if(!packageConfig?.scripts?.['deploy:vercel:preview']?.includes('vercel@69.11.0'))failures.push('package.json: Preview deploy must use the pinned Vercel CLI')
const vercelHeaders=vercelConfig?.headers??[]
const globalHeaders=vercelHeaders.find(rule=>rule.source==='/(.*)'&&!rule.has)?.headers??[]
for(const header of ['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Cross-Origin-Opener-Policy','Cross-Origin-Resource-Policy','Permissions-Policy','Content-Security-Policy'])if(!globalHeaders.some(item=>item.key.toLowerCase()===header.toLowerCase()))failures.push('vercel.json: required response header missing: '+header)
const csp=globalHeaders.find(item=>item.key.toLowerCase()==='content-security-policy')?.value??''
if(!csp.includes('https://connect.facebook.net'))failures.push('vercel.json: CSP must allow the Meta Pixel script origin')
const appHostHeaders=vercelHeaders.find(rule=>rule.has?.some(condition=>condition.type==='host'&&condition.value==='app.avenize.com'))?.headers??[]
if(!appHostHeaders.some(item=>item.key==='X-Robots-Tag'&&item.value.includes('noindex')))failures.push('vercel.json: app host must be noindex')
if(!appHostHeaders.some(item=>item.key==='Cache-Control'&&item.value.includes('no-store')))failures.push('vercel.json: app host must be non-cacheable')
const previewNoindex=vercelHeaders.some(rule=>rule.has?.some(condition=>condition.type==='host'&&typeof condition.value==='string'&&condition.value.includes('vercel'))&&rule.headers?.some(item=>item.key==='X-Robots-Tag'&&item.value.includes('noindex')))
if(!previewNoindex)failures.push('vercel.json: Preview host must be noindex')
if(!productionGuard.includes("AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1'")||!productionGuard.includes("AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS'")||!productionGuard.includes("AVENIZE_RELEASE_CERTIFICATION !== 'PASS'")||!productionGuard.includes("AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS'")||!productionGuard.includes('AVENIZE_APPROVED_RELEASE_SHA')||!productionGuard.includes("branch.stdout.trim() !== 'main'")||!productionGuard.includes("status.stdout.trim() !== ''")||!productionGuard.includes('head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()'))failures.push('scripts/guarded-vercel-production-deploy.mjs: Production release guard is incomplete')
console.log(`Infrastructure audit: ${tracked.length} tracked text files inspected; ${hosts.length} reviewed public hosts checked.`);for(const warning of warnings)console.warn(`WARN: ${warning}`);if(failures.length){console.error(`FAILED: ${failures.length} infrastructure security finding(s)`);for(const failure of failures)console.error(`FAIL: ${failure}`);process.exit(1)}console.log('PASS: infrastructure security audit completed.')
