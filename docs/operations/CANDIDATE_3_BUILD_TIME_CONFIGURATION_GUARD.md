# Candidate 3 - build-time configuration guard

On **Candidate 1's** baseline. Candidate 2 is rejected and untouched. Candidate 3
is Candidate 1 plus the four files below; the other eight Candidate 1 files keep
their recorded hashes.

## The three acceptance criteria, verified against real builds

| # | Criterion | Evidence |
|---|---|---|
| 1 | Correct configuration: no placeholder, Gate B passes | build exit 0; **0** chunks with placeholder; real host present; Gate B **exit 0** |
| 2 | Missing configuration: build fails before an artifact exists | build **exit 1**; `Cannot build: VITE_SUPABASE_URL is not set; ...`; **no dist produced** |
| 2b | Placeholder configuration | build **exit 1**; `... is a placeholder value` |
| 3 | Development opt-in cannot reach production | build exit 0 (local work); **5** placeholder chunks; Gate B **exit 1** |

Commands used (from the candidate branch, real toolchain, `npm ci`):

```
npm run build                                   # no variables        -> exit 1
VITE_SUPABASE_URL=...placeholder... npm run build  # placeholder      -> exit 1
VITE_SUPABASE_URL=<project> VITE_SUPABASE_ANON_KEY=<key> npm run build -> exit 0
npm run verify:cloudflare-build                 # on that build      -> exit 0
VITE_ALLOW_PLACEHOLDER_SUPABASE=1 npm run build  # opt-in            -> exit 0
npm run verify:cloudflare-build                 # on the opt-in build -> exit 1
```

## Why the placeholder disappears from a correct build

`supabase.ts` keeps the fallback strings behind
`import.meta.env.DEV || VITE_ALLOW_PLACEHOLDER_SUPABASE === '1'`. In a configured
production build that condition folds to `false`, the constants become `''`, and
the literals are eliminated. Candidate 2 moved them into an unconditional module
constant, which is why its correct build still carried the placeholder and Gate B
failed it.

## Files

| File | sha256 (first 32) |
|---|---|
| `scripts/verify-build-env.mjs` | `21551521478f36c25fbedb81939ea232` |
| `tests/scripts/verify-build-env.test.mjs` | `6b681ff3216baa4166d3c7749ba072db` |
| `src/lib/supabase.ts` | `44c8d5c383a6402ef7871746cb887631` |
| `package.json` | `d3b46dcd4301d864c400152b760c104e` |

## Local evidence

| Check | Result |
|---|---|
| `npx tsc -b --noEmit` | **0 errors** |
| `bash tests/scripts/deploy-production.test.sh` | 7/7 |
| `bash tests/scripts/verify-production-artifact.test.sh` | 3/3 |
| `node --test tests/scripts/verify-build-env.test.mjs` | 6/6 |

## Not covered by Candidate 3

- **The branded configuration-unavailable screen.** Session 8 owns it. Today a
  production build with the opt-in set would load with an empty URL and throw;
  the build guard makes that unreachable in normal operation.
- **Test hygiene** (Candidate 2's Fix B). Independent of the rejected Fix A and
  still worth taking, but outside these three criteria.
- No production build with the real Supabase project has been attempted; the
  configuration is not available here.

## Reviewer questions

1. Is rejecting a non-`.supabase.co` URL too strict (self-hosted Supabase, custom
   domain)? The regex assumes a hosted project.
2. Should the opt-in be removed entirely, making local builds require a real
   project?
3. Does the preview pipeline set these variables? If not, PR previews will now
   fail to build - correct fail-closed behaviour, but a pipeline change.
