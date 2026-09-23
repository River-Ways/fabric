/**
 * Bake the deploying commit into the build as a static, non-sensitive revision
 * marker so production can be tied to a specific repository commit.
 *
 * WHY THIS EXISTS
 * ---------------
 * Nothing proved which commit `app.avenize.com` was serving. The verifier
 * asserted that Workers Builds injects WORKERS_CI_COMMIT_SHA, which proves a
 * build RAN — not which revision is live. A stale deploy, a rolled-back deploy,
 * or a served-but-old asset all looked identical to the verifier.
 *
 * WHAT IT WRITES
 * ---------------
 *   dist/build-revision.json  { "commit": "<sha>", "builtAt": "<iso>" }
 *
 * `commit` is the full 40-char SHA.
 *
 * WHY .json AND NOT A HASHED ASSET PATH
 * -------------------------------------
 * This file is written AFTER `vite build` has finished, so it is NOT
 * content-hashed and has no place in vite's manifest — the earlier claim that
 * "vite hashes it" was simply wrong. It is served verbatim from the assets
 * directory (`dist/`) through the worker's ASSETS binding.
 *
 * Nothing about the verification depends on hashing: the verifier compares the
 * VALUE of `commit` against the commit under test, so a stale deploy is detected
 * by the value it serves rather than by trusting any header or filename. A plain
 * `.json` path is used so the marker lands on the asset surface without needing a
 * worker route.
 *
 * The app host sends `Cache-Control: private, no-cache, no-store, must-revalidate`
 * (see cloudflare/worker.ts), so a verifier reads the deployed value freshly
 * rather than from a shared cache.
 *
 * COMMIT RESOLUTION ORDER
 *   WORKERS_CI_COMMIT_SHA   (Cloudflare Workers Builds)
 *   GITHUB_SHA              (GitHub Actions)
 *   VERCEL_GIT_COMMIT_SHA   (preview builds, for completeness)
 *   `git rev-parse HEAD`    (local builds)
 *   "unknown"               (never fabricate a SHA)
 *
 * "unknown" is deliberate. Inventing a plausible-looking SHA would let a local
 * build masquerade as a certified revision — exactly the failure this closes.
 */
import { writeFile, mkdir, stat } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';

const distRoot = new URL('../dist/', import.meta.url);

function resolveCommit() {
  for (const key of ['WORKERS_CI_COMMIT_SHA', 'GITHUB_SHA', 'VERCEL_GIT_COMMIT_SHA']) {
    const value = process.env[key];
    if (value && /^[0-9a-f]{7,40}$/i.test(value)) return value;
  }
  try {
    return execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  } catch {
    return 'unknown';
  }
}

const commit = resolveCommit();

// dist must exist: this runs as a build step. Running it against a missing dist
// would silently produce a revision file that no deploy ever serves.
try {
  await stat(distRoot);
} catch {
  console.error('build-revision: dist/ does not exist. Run vite build first.');
  process.exit(1);
}

await mkdir(distRoot, { recursive: true });
await writeFile(
  new URL('build-revision.json', distRoot),
  `${JSON.stringify({ commit, builtAt: new Date().toISOString() }, null, 2)}\n`,
);

// The commit is the only value an external verifier compares, so print it in a
// machine-readable line that CI can capture without parsing prose.
console.log(`build-revision commit=${commit}`);
