# Live Production Release Defects — 2026-10-13

Status: **the currently-served Cloudflare release is defective.** The defects are
NOT in the integrated candidate on `main`; they are in the release Cloudflare is
serving today. Promoting the candidate (after the owner-gated steps in
`PRODUCTION_SCHEMA_DRIFT_2026-10-13.md`) is the fix.

This document records what was observed, how, and why promotion resolves it. It
was produced without production credentials — every probe is an unauthenticated
read of the public hosts.

## Executed evidence

Independent, redirect-disabled probes (curl and Python `urllib`, two clients):

```
$ curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' https://avenize.com/
307 https://avenize.com/marketing/

$ curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' https://avenize.com/pricing/
307 https://avenize.com/pricing/

$ curl -s -o /dev/null -w '%{http_code}\n' https://avenize.com/marketing/
404
```

| probe | live result | expected |
| --- | --- | --- |
| `GET https://avenize.com/` | `307 → /marketing/` | `200` marketing homepage |
| `GET https://avenize.com/marketing/` | `404` | (never linked) |
| `GET https://avenize.com/pricing` | `307 → /pricing/` | `200` pricing page |
| `GET https://avenize.com/pricing/` | `307 → /pricing/` (**loop**) | `200` pricing page |
| `GET https://avenize.com/features/crm/` | `307 → /features/crm/` (**loop**) | `200` feature page |
| `GET https://app.avenize.com/app` | `200` (SPA shell) | `200` |

Effect: **the marketing homepage is unreachable** (it 307s to a path that
404s), and every SEO landing route is an infinite 307 loop. `app.avenize.com`
(the product app) is healthy.

## Why this is a deployed-release defect, not a candidate defect

The worker in `cloudflare/worker.ts` on `main` (verified above at the cited
lines) has exactly five redirect paths and none of them touch `/` or append a
trailing slash:

- non-HTTPS → HTTPS;
- legacy host → canonical host;
- `www.avenize.com` → `avenize.com`;
- `avenize.com` + an app path → `app.avenize.com`;
- `app.avenize.com` `/` → `/app`.

On the marketing host the worker serves `/` through `fetchStaticMarketingPage`
(`/` ∈ `STATIC_MARKETING_PAGES` → `/marketing/index.html`). The `307` on `/`
and the `/pricing/` self-loop therefore cannot originate from the candidate
worker — they are the behaviour of the release deployed before it.

The candidate build carries the assets the corrected routing needs
(`public/marketing/index.html`, `public/pricing/index.html`,
`public/features/crm/index.html` are all present), so a promotion of the
candidate serves the homepage and each SEO route as a real `200` page.

## Confirmation that the candidate is not already live

The live SPA bundle is `assets/index-CNSjG6rw.js`. It does **not** contain any
of the candidate's post-login destination markers
(`avenize_post_login_redirect`, `resolvePostLoginDestination`,
`consumePendingPostLoginDestination`), so production is running an older
release. Cloudflare production is manual by policy
(`cloudflare-production.yml`: `workflow_dispatch` + typed `PROMOTE`), so a merge
to `main` does not deploy — the promotion is an explicit owner action.

## Owner action

1. Complete the owner-gated production steps in
   `PRODUCTION_SCHEMA_DRIFT_2026-10-13.md` (migration apply).
2. Promote the verified `main` to Cloudflare production
   (`Avenize Cloudflare Production`, type `PROMOTE`).
3. Re-probe: `https://avenize.com/` must return `200`, and `/pricing/`,
   `/features/crm/`, `/answers/what-is-avenize/`,
   `/alternatives/zoho/`, `/compare/avenize-vs-hubspot/` must each return
   `200` with the correct title and canonical URL — no redirect loop.

## Scope note

This is a deployment gap, not a source defect, and it is the highest-impact
launch blocker: paid traffic landing on `avenize.com` would hit a 404 or a
redirect loop. It must be cleared before any campaign spend.
