# Deployment candidate - review packet

**Status: FROZEN.** No further changes to this candidate without a new packet.
Production is unchanged and still broken.

## Scope

One objective: make the governed Cloudflare deployment route detect an
unusable artifact, and make the manual route use the same gates.

## Invariants the candidate must hold

1. A production promotion runs: env preflight -> build -> artifact verification
   -> config verification -> deploy.
2. The deployed bytes are the verified bytes (digest over `dist/`, `cloudflare/`,
   `wrangler.jsonc`, compared before and after deploy).
3. The live artifact check cannot be skipped in a promotion
   (`REQUIRE_LIVE_ARTIFACT_CHECK=1` fails the gate if the live check is off).
4. There is one deployment implementation; `deploy:cloudflare` invokes it.
5. No secret is printed by any script.
6. A bare `wrangler deploy` is not a supported production command.

## Files

| File | Change | sha256 (first 32) |
|---|---|---|
| `.github/workflows/cloudflare-production.yml` | modified | `6b02d7abb38d79f72d4f38476bf2c1e1` |
| `docs/operations/CLOUDFLARE_PRODUCTION.md` | modified | `3d8397665bd1da3f90a66206d939e0f4` |
| `docs/operations/CLOUDFLARE_RELEASE.md` | modified | `a4c7df355b93795d77ef77829c97a21c` |
| `package.json` | modified | `8bd417b1f82eb71ea68e687e7a01e3e6` |
| `scripts/verify-cloudflare-production.mjs` | modified | `ad977be0312cbf960a0f3bedcf1ac7d4` |
| `scripts/deploy-production.sh` | added | `13054b37354cc26a0820163245db27bb` |
| `scripts/verify-production-artifact.sh` | added | `435b3109b051ed50395a796477662492` |
| `scripts/verify-production-auth.sh` | added | `302cd768d1ab6d6ca1ce334f5752dfdd` |
| `scripts/cloudflare-deployment-forensics.sh` | added | `a228f835cfc52ab1b3cdcb3871c93d83` |
| `docs/operations/PRODUCTION_DEPLOYMENT_DEFECTS.md` | added | `272cda0d69a91ca0eaf0957593b5e82c` |
| `tests/scripts/deploy-production.test.sh` | added | `70d9c6a9216bba810444dc35e533fb3f` |
| `tests/scripts/verify-production-artifact.test.sh` | added | `32472655b6d3ac051ad4209a385f0b7f` |

## Diffstat (modified files)

```
.github/workflows/cloudflare-production.yml |  3 +++
 docs/operations/CLOUDFLARE_PRODUCTION.md    |  1 +
 docs/operations/CLOUDFLARE_RELEASE.md       | 24 +++++++++++++++++++++---
 package.json                                |  2 +-
 scripts/verify-cloudflare-production.mjs    | 23 +++++++++++++++++++++++
 5 files changed, 49 insertions(+), 4 deletions(-)
```

## Evidence

| Check | Result |
|---|---|
| `tests/scripts/deploy-production.test.sh` | 7/7 |
| `tests/scripts/verify-production-artifact.test.sh` | 3/3 (incl. negative control) |
| Gate C vs live production | `FAIL: live artifact is not a usable build` - exit 1 |
| Skip-guard negative control | `FAIL: ... VERIFY_CLOUDFLARE_LIVE is not set` - exit 1 |
| `node --check` on the gate | clean |
| `bash -n` on all scripts | clean |

## Questions for the reviewer

1. Does `artifact_digest()` cover every byte wrangler uploads? (It covers
   `dist/`, `cloudflare/`, `wrangler.jsonc`; if wrangler uploads anything else,
   the guarantee is incomplete.)
2. Does routing `deploy:cloudflare` through the wrapper leave any environment
   where a required variable is absent but the deploy still proceeds?
3. Is `REQUIRE_LIVE_ARTIFACT_CHECK` set on every path that can promote?
4. Can the digest check be defeated by a concurrent write during upload?
5. Does the wrapper change CI behaviour in a way that could fail a promotion
   that would previously have succeeded (and is that acceptable)?

## Reviewer verdicts - one explicit result per question

Every question must return **PASS** (with reproducible evidence), **FAIL**
(with the defect and the affected path) or **BLOCKED** (with the missing
evidence). No question may be left implicit.

| # | Question | Verdict | Evidence / defect / missing input |
|---|---|---|---|
| 1 | Digest covers every uploaded byte | | |
| 2 | No path proceeds with a required variable absent | | |
| 3 | `REQUIRE_LIVE_ARTIFACT_CHECK` on every promoting path | | |
| 4 | Digest cannot be defeated by concurrent modification | | |
| 5 | Wrapper CI failures are clear and recoverable | | |

### Q4 - the concurrency limitation, stated plainly

The digest is computed **before** the upload and re-checked **after** it. That
proves `dist/` was unchanged across the deploy window. It does **not**, by
itself, prove the bytes wrangler read at upload time equal the bytes hashed:
a writer could modify a file during the upload and restore it afterwards, and
both digests would agree.

What protects the window today is procedural, not cryptographic:

- the wrapper builds and uploads in one uninterruptible shell sequence;
- no step between digest and upload writes to `dist/`, `cloudflare/` or
  `wrangler.jsonc`;
- CI runs one promotion at a time (`concurrency: cancel-in-progress: false`).

A reviewer must decide whether that is sufficient, or require one of:
(a) build into an immutable directory that is never written after hashing;
(b) read the uploaded version's manifest back from Cloudflare and compare
hashes with the local digest (the only end-to-end proof);
(c) make `dist/` read-only between digest and upload.

The candidate does not do (a), (b) or (c). This is a known limitation, not a
claim of proof.

### Q5 - failure must be actionable

A promotion that now fails where it previously passed is acceptable only if the
operator can tell what is missing and how to fix it. The reviewer should
confirm:

- the failure names the missing variable or check, not just a non-zero exit;
- the message states what to set and where (production environment, not the
  repository);
- no partially deployed state is left behind when the gate fails before upload.

## Explicitly NOT covered

- Which route published the broken artifact (needs Cloudflare metadata).
- Any authenticated connectivity result (production config is broken).
- Alerting on a broken live configuration (D3, Session 6).
- Production recovery itself.

## How to review without deploying

```
git diff -- .github/workflows/cloudflare-production.yml package.json \
  scripts/verify-cloudflare-production.mjs \
  docs/operations/CLOUDFLARE_RELEASE.md docs/operations/CLOUDFLARE_PRODUCTION.md
bash tests/scripts/deploy-production.test.sh
bash tests/scripts/verify-production-artifact.test.sh
VERIFY_CLOUDFLARE_LIVE=1 node scripts/verify-cloudflare-production.mjs   # expect FAIL on current prod
```
