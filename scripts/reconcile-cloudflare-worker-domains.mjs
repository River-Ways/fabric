/**
 * Reconciles legacy Worker Custom Domains before a zone-route deployment.
 *
 * Avenize now uses existing Cloudflare DNS + Worker routes. Older deployments
 * created Custom Domain attachments, which can conflict with externally
 * managed DNS records. This removes only those legacy Worker-domain
 * attachments; it never modifies DNS records.
 */
import { execFileSync } from 'node:child_process';

const ACCOUNT_ID = '176c48525a48ecc8a3c35c4a22308353';
const WORKER_NAME = 'fabric';
const HOSTNAMES = new Set(['avenize.com', 'app.avenize.com']);

function runWranglerJson(args) {
  const output = execFileSync('npx', ['--yes', 'wrangler@4.133.0', ...args], {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  return JSON.parse(output);
}

function resolveToken() {
  if (process.env.CLOUDFLARE_API_TOKEN) return process.env.CLOUDFLARE_API_TOKEN;
  const auth = runWranglerJson(['auth', 'token', '--json']);
  if (!auth?.token) {
    throw new Error('Cloudflare authentication token could not be resolved.');
  }
  return auth.token;
}

async function api(path, options = {}) {
  const token = resolveToken();
  const response = await fetch(`https://api.cloudflare.com/client/v4${path}`, {
    ...options,
    headers: {
      Authorization: `Bearer ${token}`,
      ...(options.body ? { 'Content-Type': 'application/json' } : {}),
      ...(options.headers ?? {}),
    },
  });

  const body = await response.json();
  if (!response.ok || body.success !== true) {
    throw new Error(
      `Cloudflare API request failed (${response.status}): ${JSON.stringify(body.errors ?? body)}`,
    );
  }
  return body;
}

async function main() {
  const query = new URLSearchParams({
    service: WORKER_NAME,
    zone_name: 'avenize.com',
  });

  const result = await api(`/accounts/${ACCOUNT_ID}/workers/domains?${query}`);
  const domains = Array.isArray(result.result) ? result.result : [];
  const legacy = domains.filter(
    (domain) => HOSTNAMES.has(domain.hostname) && domain.service === WORKER_NAME,
  );

  if (legacy.length === 0) {
    console.log('PASS: no legacy Avenize Worker Custom Domain attachments found.');
    return;
  }

  for (const domain of legacy) {
    console.log(`Removing legacy Worker Custom Domain attachment: ${domain.hostname}`);
    await api(`/accounts/${ACCOUNT_ID}/workers/domains/${domain.id}`, {
      method: 'DELETE',
    });
  }

  console.log(`PASS: removed ${legacy.length} legacy Worker Custom Domain attachment(s).`);
  console.log('DNS records were not modified.');
}

main().catch((error) => {
  console.error(`FAIL: Cloudflare Worker-domain reconciliation failed: ${error.message}`);
  process.exit(1);
});
