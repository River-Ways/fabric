# Candidate 4 - build invocation inventory

On **Candidate 3** (`9fa65fb`). Candidates 1-3 are preserved unchanged.

Candidate 3's build guard was correct and had the wrong scope: it broke ten
workflows that build as a compile check. Candidate 4 classifies every build
invocation and enforces how each may obtain configuration.

## Classification

| Purpose | Count | Rule |
|---|---|---|
| compile-only | 7 | explicit `VITE_ALLOW_PLACEHOLDER_SUPABASE`; must not publish, package or sign |
| artifact | 9 | must supply `VITE_SUPABASE_URL`; must not use the opt-in |

Compile-only: `ci`, `capability-foundation`, `free-self-hosted-certification`,
`launch-performance`, `operationalization`, `repair-upgrade-cta`,
`wire-operational-intelligence-desks`.

Artifact: `cloudflare-preview`, `cloudflare-production`, `mobile-maestro-certification`,
`mobile-native`, `mobile-native-build`, `mobile-signed-release`,
`release-provenance`, `staging-validation`, `ux-tests`.

`mobile-maestro-certification` was initially classified compile-only by me and
the guard rejected it: it builds and installs an APK. The guard found my error,
not the other way round.

## Required validation results

| # | Test | Required | Result |
|---|---|---|---|
| 1 | Compile-only jobs work with explicit opt-in | pass | **pass** - `npm run build` with opt-in and no config: exit 0 |
| 2 | Release provenance cannot package a placeholder | fail closed | **enforced** - guard forbids the opt-in; build without config exits 1 and produces no `dist` |
| 3 | Mobile native cannot wrap a placeholder | fail closed | **enforced** - same rule; `mobile-native` supplies real config |
| 4 | Configured build contains real configuration | pass | **pass** - 0 placeholder chunks, real host present, Gate B exit 0 |
| 5 | Missing config fails before an artifact | fail | **pass** - exit 1, no `dist` |
| 6 | Placeholder config fails closed | fail | **pass** - exit 1 |
| 7 | Opt-in inherited by a configured build | Gate B rejects | **expectation corrected** - see below |
| 8 | Static guard detects a new unclassified build | fail | **pass** - 6/6 negative controls |
| 9 | Promotion inspects the exact artifact | pass | **by inspection** - one job: build, verify, digest, deploy, re-digest |

### Validation 7 - the expected result was wrong, not the code

The test assumed that a configured build carrying the opt-in would embed
placeholder literals. It does not: with a real URL, `supabaseUrl || fallbackUrl`
folds to the real URL and the unused fallback is eliminated. Measured:
**0 placeholder chunks, Gate B exit 0** - a correct artifact, correctly accepted.

The dangerous case is the opposite one, and it is covered: opt-in with **missing**
configuration builds successfully (exit 0, as intended for local work) but
carries the placeholder and is rejected by Gate B (**exit 1**). The opt-in
cannot rescue a placeholder build past the gate.

Residual risk to record: if the opt-in were ever set in a production
environment *and* the configuration were absent, the build would succeed and only
Gate B would stop it. That is one control, not two.

## Files

| File | sha256 (first 32) |
|---|---|
| `.github/workflows/ci.yml` | `fa4ae3be41ceb78c1928a512d8ce7cff` |
| `.github/workflows/capability-foundation.yml` | `e9c7eb0eb24509d659386d87d198b34d` |
| `.github/workflows/free-self-hosted-certification.yml` | `b459451b9e0ac2f3adbd5cd18faa4455` |
| `.github/workflows/launch-performance.yml` | `99ead9916492df4f4e3bffca88f526f5` |
| `.github/workflows/mobile-maestro-certification.yml` | `dfa2bc66cc388de8395f3619e2e461fb` |
| `.github/workflows/mobile-native.yml` | `582f6fdf4fd655693a8176aab31b82dc` |
| `.github/workflows/operationalization.yml` | `ea8c663e11cbb064fa6c28167e57865f` |
| `.github/workflows/release-provenance.yml` | `0dc3b9d3210a145a618e49a6ba62561a` |
| `.github/workflows/repair-upgrade-cta.yml` | `ed0297c62620e5e14c58b8b4f7c2a521` |
| `.github/workflows/wire-operational-intelligence-desks.yml` | `6670c46622dfbfa51849c3ba1e07a089` |
| `scripts/verify-workflow-build-env.mjs` | `45b1f9fe26b929ea49c3442e64247d87` |
| `tests/scripts/verify-workflow-build-env.test.mjs` | `054ca02bf4a13131dbcbce75bd873652` |
| `package.json` | `c4c9b31c0f014c6878655fc9746d7ad3` |

## Local evidence

| Check | Result |
|---|---|
| `node scripts/verify-workflow-build-env.mjs` | 16 invocations classified and consistent |
| `node --test tests/scripts/verify-workflow-build-env.test.mjs` | 6/6 |
| `npx tsc -b --noEmit` (inherited from C3) | 0 errors |

## Not verified

- **YAML structure was not parsed.** PyYAML is unavailable in this environment
  and no YAML parser was installed; the workflow edits are mechanical and
  consistently indented, but a parser must confirm them before CI.
- No CI run exists to prove the ten workflows now pass.
- `*.supabase.co` URL policy remains unresolved (see Candidate 3 question 1).
