import { execFileSync } from 'node:child_process';
import { promises as dns } from 'node:dns';
import { readFile } from 'node:fs/promises';
import { extname } from 'node:path';

const failures = [];
const warnings = [];
const tracked = execFileSync('git', ['ls-files', '-z'], { encoding: 'utf8' })
  .split('\0')
  .filter(Boolean)
  .filter((p) => !p.startsWith('node_modules/') && !p.startsWith('dist/') && !p.endsWith('.lock'));

const privateIpv4 = /\b(?:10\.(?:\d{1,3}\.){2}\d{1,3}|192\.168\.(?:\d{1,3}\.)\d{1,3}|172\.(?:1[6-9]|2\d|3[0-1])\.(?:\d{1,3}\.)\d{1,3})\b/g;
const credentialPatterns = [
  /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/,
  /(?:sk_(?:live|test)_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,})/,
];
const debugHostPattern = /https?:\/\/[^\s'"]*(?:all-hands\.dev|localhost(?::\d+)?|127\.0\.0\.1(?::\d+)?)/i;
const generatedAssetPattern = /^(?:public\/tesseract\/|.*\.(?:wasm\.js|min\.js))$/i;
const developmentReferenceAllowed = /^(?:AGENTS\.md|.*(?:^|\/)(?:tests?|docs?|scripts)\/|.*(?:^|\/)(?:playwright|lighthouserc|vite(?:\.[^.]+)?\.config)\.[^/]*|.*(?:^|\/)(?:package\.json|vitest\.config\.[^/]+|playwright\.config\.[^/]+))/i;

for (const path of tracked) {
  const ext = extname(path).toLowerCase();
  if (['.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico', '.woff', '.woff2', '.ttf', '.pdf'].includes(ext)) continue;
  let text;
  try { text = await readFile(path, 'utf8'); } catch { continue; }

  if (privateIpv4.test(text) && !developmentReferenceAllowed.test(path)) failures.push(`${path}: private IP literal found`);
  privateIpv4.lastIndex = 0;

  if (!generatedAssetPattern.test(path)) {
    for (const pattern of credentialPatterns) {
      if (pattern.test(text)) {
        failures.push(`${path}: possible credential material found`);
        break;
      }
    }
  }

  if (debugHostPattern.test(text) && !developmentReferenceAllowed.test(path)) {
    failures.push(`${path}: development/runtime host reference found`);
  }

  if (/\.env(?:\.|$)/i.test(path) && !/\.example(?:\.|$)/i.test(path)) {
    failures.push(`${path}: environment file is tracked`);
  }
  if (/\.map$/i.test(path)) failures.push(`${path}: source map is tracked`);
}

// Public DNS names and edge-provider records are discoverable by design. The
// security boundary is the absence of a directly reachable private origin.
// AVENIZE_PUBLIC_HOSTS is the canonical, reviewed hostname inventory used by CI.
const hosts = (process.env.AVENIZE_PUBLIC_HOSTS || 'avenize.com,app.avenize.com,avenize.riverwayse.com')
  .split(',').map((v) => v.trim().toLowerCase()).filter(Boolean);
const allowedHosts = new Set(['avenize.com', 'app.avenize.com', 'avenize.riverwayse.com']);

for (const host of hosts) {
  if (!allowedHosts.has(host)) {
    failures.push(`${host}: public hostname is not in the reviewed Avenize DNS inventory`);
    continue;
  }

  let resolved = false;
  try {
    const addresses = await dns.resolve4(host);
    resolved = addresses.length > 0;
    for (const address of addresses) {
      if (/^(10\.|127\.|169\.254\.|192\.168\.|172\.(?:1[6-9]|2\d|3[0-1])\.)/.test(address)) {
        failures.push(`${host}: resolves to private/link-local address ${address}`);
      }
    }
  } catch (error) {
    warnings.push(`${host}: A record lookup failed (${error.code || error.message})`);
  }

  try {
    const addresses6 = await dns.resolve6(host);
    resolved ||= addresses6.length > 0;
    for (const address of addresses6) {
      if (/^(fc|fd|fe80:)/i.test(address)) {
        failures.push(`${host}: resolves to private/link-local IPv6 address ${address}`);
      }
    }
  } catch (error) {
    if (!['ENODATA', 'ENOTFOUND'].includes(error.code)) warnings.push(`${host}: AAAA lookup unavailable (${error.code || error.message})`);
  }

  try {
    const cname = await dns.resolveCname(host);
    for (const target of cname) {
      const normalized = target.replace(/\.$/, '').toLowerCase();
      try {
        const targetAddresses = await dns.resolve4(normalized);
        if (targetAddresses.length) resolved = true;
      } catch (error) {
        failures.push(`${host}: CNAME target ${target} does not resolve (${error.code || error.message})`);
      }
    }
  } catch (error) {
    if (!['ENODATA', 'ENOTFOUND'].includes(error.code)) warnings.push(`${host}: CNAME lookup unavailable (${error.code || error.message})`);
  }

  if (!resolved) warnings.push(`${host}: no public A/AAAA resolution observed`);
}

const vercel = await readFile('vercel.json', 'utf8').catch(() => '');
for (const header of ['Strict-Transport-Security', 'X-Content-Type-Options', 'X-Frame-Options', 'Referrer-Policy', 'Cross-Origin-Opener-Policy', 'Cross-Origin-Resource-Policy', 'Permissions-Policy', 'X-Permitted-Cross-Domain-Policies', 'Content-Security-Policy-Report-Only']) {
  if (!vercel.includes(`"key":"${header}"`)) failures.push(`vercel.json: required security header missing: ${header}`);
}
if (!vercel.includes('Cache-Control')) failures.push('vercel.json: cache policy missing');

console.log(`Infrastructure audit: ${tracked.length} tracked text files inspected; ${hosts.length} reviewed public hosts checked.`);
for (const warning of warnings) console.warn(`WARN: ${warning}`);
if (failures.length) {
  console.error(`FAILED: ${failures.length} infrastructure security finding(s)`);
  for (const failure of failures) console.error(`FAIL: ${failure}`);
  process.exit(1);
}
console.log('PASS: no private IPs, tracked credentials, unauthorized runtime debug hosts, source maps, environment files, private DNS answers, unreviewed public hosts, dangling CNAMEs, or missing baseline headers detected. Public DNS/edge records remain intentionally discoverable and are not treated as secrets.');