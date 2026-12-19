# Cloudflare production build configuration — operator runbook

**Purpose:** restore production authentication. `app.avenize.com` currently
serves a bundle that cannot reach the database (see
`PRODUCTION_CONNECTIVITY_DEFECT_2026-12-18.md`).

This document identifies **who builds production**, the **exact configuration
required**, and the **evidence that proves it worked**. Entering variables is not
proof; a working sign-in is.

## 1. Which path builds production today

| Path | Status |
|---|---|
| GitHub `cloudflare-production.yml` | **Not publishing.** Its last runs (2026-12-11) all failed with `runner=none` — the Actions runner outage. No successful run since. |
| Cloudflare **Workers Builds** (Git integration) | **The publisher.** `wrangler.jsonc` declares no `build` block, so the Worker is built by Cloudflare from the repository and deployed with `dist/`. Its build environment has no `VITE_*` variables, which is exactly why the deployed chunk contains `placeholder.supabase.co`. |
| Manual `wrangler deploy` | Possible, and the same fix applies: build with the variables present. |

Confirm before acting: if the Cloudflare project is not connected to the
repository, the publisher is a manual deploy and step 2 applies to whoever runs
it.

## 2. The configuration

Cloudflare dashboard → **Workers & Pages** → `avenize` → **Settings** → **Build**
→ **Variables and secrets** (build-time, not runtime):

| Name | Value | Notes |
|---|---|---|
| `VITE_SUPABASE_URL` | `https://<project-ref>.supabase.co` | The project URL already used by the GitHub workflow secret of the same name |
| `VITE_SUPABASE_ANON_KEY` | publishable / anon key | **Not** the service-role key |
| `REQUIRE_DEPLOY_ENV` | `1` | Belt and braces: makes the guard fail closed even if Cloudflare does not expose `WORKERS_CI` |

**Build command must remain `npm run build`.** That is the guarded path: it now
runs `verify-deploy-env.mjs` first and fails closed when a deploy context has no
database configuration.

**Which key.** The anon/publishable key is designed to be public — it is shipped
in the browser bundle and RLS is the boundary. The service-role key bypasses RLS
and must never be a build variable. If the value starts with `sb_publishable_`
it is the right one; a JWT whose payload contains `"role":"service_role"` is the
wrong one and must be removed immediately.

**Expected consequence of the guard:** once the guard is merged, Cloudflare
builds will **fail** until these variables exist. That is the intended behaviour
— a failed build instead of a dead product.

## 2a. Safe order of operations (do not merge the guard first)

Fixing production does **not** require merging the guard. The repair is the
build configuration. Merge the guard afterwards, as prevention.

| Step | Action | Pass condition |
|---|---|---|
| 1 | Add the three build variables in Cloudflare | Variables saved |
| 2 | Rebuild from the **current** `main` (no guard yet) | Build succeeds, no `VITE_*` warnings |
| 3 | Run `node scripts/verify-deployed-assets.mjs https://app.avenize.com` | 4/4 |
| 4 | Test signup, verification, login, recovery, navigation | A real session exists |
| 5 | **Then** merge the guard (PR #978) | The next Cloudflare build passes with the variables present |
| 6 | If step 5 fails, the variables are missing or misnamed — not the guard | Build log names the missing variable |

This ordering means the fail-closed guard can never be the reason production
stops building. If step 5 fails, the guard is doing its job and naming what is
absent.

## 3. Verification, in order

Each step has a pass condition. Do not proceed on a failed step.

### 3.1 The build ran the guard
Cloudflare build log shows `verify-deploy-env.mjs` passing with no
`VITE_SUPABASE_*` warnings. **PASS** = no warnings and the build completed.

### 3.2 The deployed assets carry the configuration

```bash
node scripts/verify-deployed-assets.mjs https://app.avenize.com
```

**PASS** = 4/4, the chunk carries a `*.supabase.co` project URL and no
`placeholder.supabase.co`. This script prints the host only — never a key value.

### 3.3 Authentication works in the deployed application

| Flow | PASS condition |
|---|---|
| Signup | A new address receives the verification email and the account is created |
| Email verification | The link returns to the app and the session is established |
| Login | An existing account reaches `/app` |
| Password recovery | The reset email arrives and a new password works |
| Authenticated navigation | Two or three workspace pages load real data (no empty state caused by a failed request) |

**A green build is not a pass here.** The only pass is a session in the browser.

### 3.4 Brand isolation, once authentication works

```bash
E2E_EMAIL=... E2E_PASSWORD=... node scripts/verify-brand-isolation.mjs
```

Desktop and mobile, tenant switching where available, sign-out clearing. Add
`E2E_EMAIL_2` / `E2E_PASSWORD_2` for the two-business check.

## 4. Rollback

If the new build behaves worse than the current one, roll back to the previous
deployment in Cloudflare. The current deployment is already non-functional, so
there is little to lose — but record which deployment was live before the change.

## 5. What "enforced in Cloudflare's build environment" means

The guard fails closed when it detects a deploy context: `CF_PAGES`,
`WORKERS_CI`, `CF_PAGES_BRANCH` or `VERCEL`, or an explicit
`REQUIRE_DEPLOY_ENV=1`. Cloudflare Workers Builds sets `WORKERS_CI`; setting
`REQUIRE_DEPLOY_ENV=1` as a build variable makes the enforcement independent of
that detection. Both together are the reason the guard cannot silently pass.

The independent proof remains step 3 above: it inspects the artifact that was
actually published, so a guard that failed to detect the context cannot hide.

## 6. Rules

- No secret is to be printed, committed, pasted into a document, or included in
  a build log. The verification scripts report presence and host only.
- No production change is made from this repository. This runbook is the
  operator's action list.
- Report every step as PASS / FAIL / BLOCKED / NOT APPLICABLE. A step that could
  not be run is never recorded as a pass.
