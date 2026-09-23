#!/usr/bin/env node
/**
 * Prove that the authoritative host is serving the expected commit.
 *
 * WHAT IT CLOSES
 * --------------
 * "Workers Builds is configured" and "a build ran" were treated as proof of
 * deployment. Neither answers the only question that matters for release
 * certification: is the commit I intend to ship the commit the host is serving?
 * A stale deploy, a rollback, or an un-deployed merge all satisfy the weaker
 * claim.
 *
 * This compares the commit baked into the build (scripts/build-revision.mjs)
 * and served at /build-revision.json with the commit under test.
 *
 * OUTPUT (stable, greppable — the mandate asks for exactly this shape)
 *   EXPECTED COMMIT:
 *   ACTUAL CLOUDFLARE DEPLOYED COMMIT:
 *   AUTHORITATIVE HOST:
 *   LIVE SERVED REVISION:
 *   MATCH:
 *
 * EXIT CODES
 *   0  MATCH: YES                  — host serves the expected commit
 *   3  can't reach the host        — refusal, never a pass
 *   4  reached, revision missing   — the deploy predates this marker
 *   5  reached, revision differs   — STALE DEPLOY, the failure this exists for
 *
 * Never converts "unknown" into PASS. An unreachable host, a missing marker, or
 * a differing SHA are all reported as failures, because each means production is
 * NOT proven to be the commit under test.
 */
import { readFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';

const APP_HOST = 'https://app.avenize.com';
const REVISION_PATH = '/build-revision.json';

const host = (process.env.APP_URL || APP_HOST).replace(/\/$/, '');

function resolveExpected() {
  if (process.env.WORKERS_CI_COMMIT_SHA) return process.env.WORKERS_CI_COMMIT_SHA;
  if (process.env.GITHUB_SHA) return process.env.GITHUB_SHA;
  try {
    return execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  } catch {
    return 'unknown';
  }
}

const expected = resolveExpected();
console.log(`EXPECTED COMMIT: ${expected}`);
console.log(`CLOUDFLARE DEPLOYED COMMIT: ${process.env.WORKERS_CI_COMMIT_SHA || '(not set — not a Workers Builds run)'}`);
console.log(`AUTHORITATIVE HOST: ${host}`);

let live = null;
let reachable = false;
try {
  // cache: no-store so a cached asset cannot report a stale-but-matching SHA.
  const res = await fetch(`${host}${REVISION_PATH}`, { cache: 'no-store' });
  reachable = true;
  if (res.ok) {
    live = JSON.parse(await res.text()).commit ?? null;
  } else {
    console.log(`LIVE SERVED REVISION: (HTTP ${res.status} — marker not served)`);
  }
} catch (error) {
  console.log(`LIVE SERVED REVISION: (unreachable: ${String(error.message).slice(0, 80)})`);
}

if (!reachable) {
  console.log('MATCH: NO (host unreachable — cannot certify)');
  console.error('\nRESULT: DEPLOYMENT NOT VERIFIED');
  process.exit(3);
}

if (!live) {
  console.log('LIVE SERVED REVISION: (absent)');
  console.log('MATCH: NO');
  console.error(
    '\nRESULT: DEPLOYMENT NOT VERIFIED\n' +
      '        The host is reachable but serves no build revision. Every deploy\n' +
      '        from this commit forward will carry it, so this most likely means\n' +
      '        the live deploy predates build-revision.mjs — i.e. production is\n' +
      '        NOT the commit under test.',
  );
  process.exit(4);
}

console.log(`LIVE SERVED REVISION: ${live}`);
const match = expected !== 'unknown' && live === expected;
console.log(`MATCH: ${match ? 'YES' : 'NO'}`);

if (!match) {
  console.error(
    '\nRESULT: DEPLOYMENT NOT VERIFIED\n' +
      `        expected ${expected}\n` +
      `        served   ${live}\n` +
      '        Production is serving a different revision than the one under test.',
  );
  process.exit(5);
}

console.log('\nRESULT: DEPLOYMENT VERIFIED');
console.log(`        ${host} is serving ${live}`);
process.exit(0);
