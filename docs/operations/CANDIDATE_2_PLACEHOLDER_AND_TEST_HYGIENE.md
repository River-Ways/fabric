# Candidate 2 - placeholder fallback and test hygiene

**Separate from the frozen 12-file candidate, which is unchanged.** Candidate 2
is Candidate 1 plus the four files below; the other eight Candidate 1 files keep
their recorded hashes.

## Fix A - the application no longer hides missing configuration

`src/lib/supabase.ts` fell back to `https://placeholder.supabase.co` /
`placeholder-anon-key` when the build variables were absent. A misconfigured
build therefore started, rendered and logged a console error while connecting to
nothing. This is the mechanism that let a broken artifact look successful.

Configuration is now resolved by a pure function, `resolveSupabaseConfig()`:

| Situation | Behaviour |
|---|---|
| Both values present | configured |
| Production build, missing or placeholder | **throws** with the variable names |
| Development build | placeholder retained, `configured=false` |
| `VITE_ALLOW_PLACEHOLDER_SUPABASE=1` | opt-in placeholder, `configured=false` |

## Fix B - the deploy test no longer contaminates the repository

`tests/scripts/deploy-production.test.sh` wrote `dist/tamper.txt` into the
repository. `dist/` is gitignored, but a bare `wrangler deploy` after a test run
would have published a directory containing only that file. Every case now runs
in a temporary working directory, and the suite asserts `dist/` is untouched.

## Files

| File | sha256 (first 32) |
|---|---|
| `src/lib/supabaseConfig.ts` | `f59b3dacea4a60b948a281fb72085c58` |
| `src/lib/supabase.ts` | `e24b8d3e1a5fe1d3b6b51b8d649ecb7f` |
| `tests/scripts/deploy-production.test.sh` | `d6834a73fb2dc300ee0c946044d4cef5` |
| `tests/scripts/supabase-config.test.mjs` | `8b3ad4fc28d0b584ad5e26d00d472110` |

## Evidence

| Check | Result |
|---|---|
| `node --test tests/scripts/supabase-config.test.mjs` | 6/6 |
| `bash tests/scripts/deploy-production.test.sh` | 8/8 (was 7; +1 hygiene assertion) |
| Repository `dist/` after the suite | absent |

## Not verified locally

- No `node_modules`, so `tsc` and `vitest` were not run. The type-level
  correctness of `supabase.ts` against `resolveSupabaseConfig` is unproven here
  and must be checked by the reviewer or CI.
- `import.meta.env.PROD` behaviour is Vite's; the resolver is tested with the
  flag passed explicitly, not through a real production bundle.

## Reviewer questions

1. Is throwing at module load the right failure mode, or should the app render a
   configuration screen instead? A throw yields a blank page with a clear
   console error; a screen is better UX but touches the shell.
2. Should `VITE_ALLOW_PLACEHOLDER_SUPABASE` exist at all, or is any placeholder
   build unacceptable?
3. Does the hermetic test still exercise the same code path as before (it now
   runs in a temp directory, so relative paths differ)?
