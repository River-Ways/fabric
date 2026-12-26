# Production Supabase project identity — release gate

**Identity status:** UNRESOLVED

**Verified production project reference:** UNRESOLVED

## Observed configuration

| Evidence source | Project reference | What it proves |
|---|---|---|
| Tracked `.env.production` | `kgsgqvatyleetyquffya` | The release candidate's default Vite client configuration targets this project. |
| Cloudflare production Worker build project reference (read-only inspection, 2026-12-26) | `kgsgqvatyleetyquffya` | The configured production build variable `VITE_SUPABASE_URL` targets this project. |
| Production RLS exposure snapshot dated 2026-12-25 | `kgsgqvatyleetyquffya` | The 540-table RLS and RPC snapshot is for this project only. |
| Owner-identified production reference | `bpxxqrrulhvvzjvndhxm` | A separate production project reference has been identified, but this connection could not independently inspect its project metadata or catalog. |

## Release decision

These references conflict. The current repository and Cloudflare build configuration consistently point to `kgsgqvatyleetyquffya`, while the separately identified production reference is `bpxxqrrulhvvzjvndhxm`.

**Do not change the URL or key, merge PR #1105, run production migrations, or promote a deployment until the project identity is reconciled.** Switching the shared production build to another Supabase project could disconnect existing accounts or point the live app at a database that does not own the current customer records.

The Supabase connector can read metadata for `kgsgqvatyleetyquffya`: it is an active, healthy project in `eu-north-1`, named `akinsify00511-cpu's Project`. That proves the project exists and is accessible, not that it owns live production customer records. A metadata read for `bpxxqrrulhvvzjvndhxm` returned a permission error. Therefore this release process still cannot establish which project owns the live auth users, business rows, migration history, Auth configuration, and production API endpoint.

## Evidence required to close this gate

The authorized project owner must verify, without sharing secret keys:
1. Which project owns the live production auth users and business records.
2. The project reference shown in the Supabase dashboard and its API URL.
3. That the production Worker build URL, `.env.production`, RLS snapshot, and migration ledger all refer to that same project.
4. If `bpxxqrrulhvvzjvndhxm` is canonical, a reviewed migration/data reconciliation plan before any shared production build target is changed.

When verified, update this document's status to **VERIFIED**, set the verified project reference, refresh the RLS catalog audit against that project, and rerun the release gates. Never infer identity from a project label such as "production" in a local file.
