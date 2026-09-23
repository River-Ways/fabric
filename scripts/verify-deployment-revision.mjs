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
 *   6  blocked by a Cloudflare challenge — environmental, NOT a stale deploy
 *
 * Never converts "unknown" into PASS. An unreachable host, a missing marker, or
 * a differing SHA are all reported as failures, because each means production is
 * NOT proven to be the commit under test.
 *
 * Exit 6 exists because "I could not check" and "I checked and it is wrong" are
 * different findings, and conflating them sends an investigation in the wrong
 * direction. This host sits behind a managed challenge that answers every
 * request with 403 + `cf-mitigated: challenge`; bypassing that would be
 * circumventing a security control, so the honest output is BLOCKED_EXTERNAL.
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
let challenged = false;
let markerAbsent = false;
try {
  // cache: no-store so a cached asset cannot report a stale-but-matching SHA.
  const res = await fetch(`${host}${REVISION_PATH}`, { cache: 'no-store' });
  reachable = true;
  // A Cloudflare managed challenge is an environmental block, not a finding
  // about the deploy. Detect it from the header (machine-readable) rather than
  // guessing at HTML, and report it as such.
  if (res.headers.get('cf-mitigated') === 'challenge') {
    challenged = true;
    console.log(`LIVE SERVED REVISION: (blocked by a Cloudflare challenge — HTTP ${res.status})`);
  } else if (!res.ok) {
    markerAbsent = true;
    console.log(`LIVE SERVED REVISION: (HTTP ${res.status} — marker not served)`);
  } else {
    // A 200 does NOT imply the marker exists. The worker is configured with
    // not_found_handling: "single-page-application", so an absent path is served
    // the SPA shell as text/html with status 200. Parsing that as JSON throws,
    // which would be indistinguishable from a network failure if this parse sat
    // in the fetch try-block — it would be reported as "unreachable" when the
    // host is in fact reachable and simply has no marker. That is precisely the
    // "could not check" vs "checked and it is wrong" confusion this script
    // exists to prevent, so the parse is isolated and the content type is
    // checked explicitly.
    const contentType = res.headers.get('content-type') || '';
    const text = await res.text();
    if (!contentType.includes('json')) {
      markerAbsent = true;
      console.log(`LIVE SERVED REVISION: (absent — served ${contentType || 'unknown type'}, likely the SPA shell)`);
    } else {
      try {
        live = JSON.parse(text).commit ?? null;
      } catch {
        markerAbsent = true;
        console.log('LIVE SERVED REVISION: (absent — served malformed JSON)');
      }
      if (!live && !markerAbsent) {
        markerAbsent = true;
        console.log('LIVE SERVED REVISION: (absent — JSON served without a commit field)');
      }
    }
  }
} catch (error) {
  console.log(`LIVE SERVED REVISION: (unreachable: ${String(error.message).slice(0, 80)})`);
}

if (challenged) {
  console.log('MATCH: UNKNOWN (blocked before the revision could be read)');
  console.error(
    '\nRESULT: DEPLOYMENT NOT VERIFIED (BLOCKED_EXTERNAL)\n' +
      '        The authoritative host answered with a Cloudflare managed\n' +
      '        challenge (cf-mitigated: challenge). The revision could not be\n' +
      '        read, so this is NOT evidence of a stale deploy and NOT evidence\n' +
      '        of a correct one. Bypassing the challenge would circumvent a\n' +
      '        security control and is not attempted.\n' +
      '        To certify, run this from a context Cloudflare permits (e.g. an\n' +
      '        allowlisted CI egress IP) or temporarily allowlist the\n' +
      '        /build-revision.json path in the WAF.',
  );
  process.exit(6);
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
