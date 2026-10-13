# Live Production Release Defects — 2026-10-13

Status: the currently-served Cloudflare release is defective, **and so was the
candidate on `main` until PR #477.** The earlier draft of this document claimed
the candidate was already correct; that was wrong. The defect was reproduced
against the real Worker and is fixed by `wrangler.jsonc` +
`cloudflare/worker.ts` in PR #477.

This document records what was observed, how it was diagnosed, and how PR #477 fixes it. It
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

## Root cause — reproduced, not inferred

Cloudflare's **default asset `html_handling`** canonicalises an explicit
`/x/index.html` asset fetch into a `307` to `/x/`. The Worker's marketing handler
resolves a page by requesting `${pathname}/index.html`, so:

- `/pricing` → fetch `/pricing/index.html` → `307 /pricing/` → fetch
  `/pricing/index.html` → … (loop);
- `/` → fetch `/marketing/index.html` → `307 /marketing/` → `/marketing/` is not
  a page → `404`.

Reproduced by running the repository's Worker locally —
`npx wrangler@4.133.0 dev --local-protocol https` against the real `dist/` — and
probing with `Host: avenize.com`. The local server reproduced every production
symptom exactly (307 on `/` and `/pricing/`, 404 on `/marketing/`), which is what
proved the cause and disproved the earlier "candidate is fine" claim.

## Fix (PR #477)

- `wrangler.jsonc`: `assets.html_handling = "none"` — removes the implicit
  `/index.html` canonicalisation.
- `cloudflare/worker.ts`: serve the SPA shell explicitly on the app host
  (`spaShellRequest`), because the implicit `not_found_handling` SPA fallback
  relied on the same asset behaviour.

## Verification (executed against the real Worker + real dist)

```
before                      after
/            307 /marketing/ 404   200  (marketing homepage)
/pricing     307 loop               200
/pricing/    307 loop               200
/features/crm/ 307 loop             200
/answers/... 307 loop               200
/alternatives/zoho/ 307 loop        200
unknown      404                    404  (unchanged)
```

App host (`Host: app.avenize.com`, `routes` stripped for local dev — the 308s
seen with `routes` present are a wrangler-dev custom-domain artifact): `/app`,
`/login`, `/app/crm`, unknown paths all serve the SPA shell `200`; `assets/*`
`200`.

Regression guard: `tests/frontend/lib/workerAssetRouting.test.ts` (negative-
tested — it fails when `html_handling` is restored to the default).

## Owner action

Cloudflare production is manual by policy (`cloudflare-production.yml`:
`workflow_dispatch` + typed `PROMOTE`). Merging does not deploy. After promoting
the verified `main`, re-probe and confirm:

- `https://avenize.com/` → `200` (marketing homepage);
- `/pricing/`, `/features/crm/`, `/answers/...`, `/alternatives/...`,
  `/compare/...` → `200`, no redirect loop.

## Scope note

This was the highest-impact launch blocker on the public surface: paid traffic to
`avenize.com` would have hit a 404 or a redirect loop. It must be cleared —
by promoting the fixed release — before any campaign spend.

## Live resolution (verified after promotion)

The fixed release is now serving. Re-probed 2026-10-13:

```
$ curl -s -o /dev/null -w "%{http_code}\n" https://avenize.com/           -> 200
$ curl -s -o /dev/null -w "%{http_code}\n" https://avenize.com/pricing/   -> 200
$ curl -s -o /dev/null -w "%{http_code}\n" https://avenize.com/marketing/ -> 404
$ curl -s -o /dev/null -w "%{http_code} %{redirect_url}\n" https://avenize.com/signup
308 https://app.avenize.com/signup
```

- **49/49 sitemap routes return 200** (live), and **none** is served behind a
  Cloudflare challenge. Titles and canonicals are correct, e.g.
  `/` -> "Avenize - The Business Operating System", `/pricing/` ->
  "Avenize Pricing ...", `/answers/what-is-avenize/` -> "What Is Avenize?".
- `/robots.txt`, `/sitemap.xml`, `/llms.txt` -> `200`; unknown marketing paths ->
  `404` (no misleading SPA shell).
- `app.avenize.com/app` -> `200` with `cache-control: private, no-store` and
  `x-robots-tag: noindex, nofollow`.

The earlier Cloudflare managed-challenge condition (403 `cf-mitigated: challenge`)
is **no longer present** on the public surface.

Object-level contract probe: **43 passed / 2 failed / 0 not-confirmable**. The two
remaining failures are production **migration drift**, not release defects - see
`PRODUCTION_SCHEMA_DRIFT_2026-10-13.md`.
