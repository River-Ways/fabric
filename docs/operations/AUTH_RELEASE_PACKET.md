# Authentication release packet

Status: **INCOMPLETE — no production action authorised.**
Every row below is evidence or it is `NOT RUN`. A checked box requires an
artefact (log line, response body, email header) recorded next to it.

Rule: the migration, the function deployment, the secret and the hook repoint are
**one change**, applied only after this packet is complete and independently
reviewed.

## 0. What is being released

| Item | Value |
|---|---|
| Function | `auth-email-hook` (`supabase/functions/auth-email-hook`) |
| Migration | `20261219120000_auth_email_hook_deliveries.sql` (table, claim function, health view) |
| Secret | `SEND_EMAIL_HOOK_SECRET` (from Authentication → Hooks) |
| Hook | Authentication → Hooks → *Send Email* → URI + secret |
| Live GoTrue | `v2.200.0` (measured `GET /auth/v1/health`) |

## 1. Compatibility — six checks against GoTrue v2.200.0

| # | Check | Status | Evidence |
|---|---|---|---|
| 1 | Signed content is `{webhook-id}.{webhook-timestamp}.{body}`, HMAC-SHA256, secret = `v1,whsec_…` | NOT RUN | |
| 2 | Payload keys recorded for `signup`, `recovery`, `invite`, `magiclink`, `email_change` | NOT RUN | |
| 3 | Secure email change arrives as one delivery with both tokens, or two deliveries | NOT RUN | |
| 4 | `200` + JSON accepted; non-200 triggers a retry | NOT RUN | |
| 5 | Retry timing observed (sets the real duplicate window) | NOT RUN | |
| 6 | Function receives the request with platform JWT verification disabled | NOT RUN | |

Method: point the hook at a **staging** function that logs the raw body and the
three headers, perform each action, and record the observation. Do not infer any
of the six from documentation — the receiver was written from the documented
contract and has never seen a real delivery.

Divergence found here is a code change, not a configuration workaround.

## 2. Cloudflare operator evidence

| Check | Status | Evidence |
|---|---|---|
| Worker build command is `npm run build:cloudflare` (sets `PUBLISHING=1`) | NOT RUN | |
| Automatic Workers Builds enabled or disabled, per release policy | NOT RUN | |

Until both are recorded, the publish guard (#980) is enforced only where
`PUBLISHING`/`WORKERS_CI`/`CF_PAGES` is present.

## 3. Integration proof

| Check | Status | Evidence |
|---|---|---|
| Deployed function rejects an unsigned POST (`401`) | NOT RUN | |
| Deployed function accepts a correctly signed POST | NOT RUN | |
| Claim row written; `auth_email_hook_delivery_health` reflects it | NOT RUN | |
| A retry with the same webhook id does not resend | NOT RUN | |

Commands (after approval only):

```bash
curl -s -o /dev/null -w '%{http_code}\n' -X POST \
  "https://<ref>.supabase.co/functions/v1/auth-email-hook" -d '{}'          # expect 401
```

## 4. Real inbox proof

| Check | Status | Evidence |
|---|---|---|
| Signup confirmation received | NOT RUN | |
| Link opens and confirms the account | NOT RUN | |
| Recovery received; link opens the reset flow | NOT RUN | |
| Invitation received; link joins the workspace with the intended role | NOT RUN | |

A `200` from `/recover` proves the hook answered, not that mail arrived. Receipt
and successful link use are recorded separately.

## 5. Migration and deployment plan (one change)

Order matters; each step is verified before the next.

1. Record the **current** hook URI and secret (rollback reference). Do not change it yet.
2. Apply the migration with `SUPABASE_DB_URL` and `ON_ERROR_STOP=1`. Verify:
   `select * from public.auth_email_hook_delivery_health;` returns rows/columns,
   and `has_function_privilege('anon','public.claim_auth_email_hook_delivery(text,text,text)','EXECUTE')` is `false`.
3. Deploy with JWT verification **off** (GoTrue authenticates by signature):
   `npx supabase functions deploy auth-email-hook --project-ref <ref> --no-verify-jwt`
4. Set `SEND_EMAIL_HOOK_SECRET`; confirm `RESEND_API_KEY` and `EMAIL_FROM` exist.
5. Run §3 probes against the deployed function.
6. Repoint the hook, then run §4.
7. Watch `auth_email_hook_delivery_health` for 24h: `stale_claims` must stay 0.

## 6. Rollback

Trigger: §4 fails, or `stale_claims > 0` persists, or signup/recovery error rates rise.

1. Restore the previously recorded hook URI and secret (the old endpoint, even if it fails — that is the known state).
2. `npx supabase functions delete auth-email-hook`
3. `drop view if exists public.auth_email_hook_delivery_health;`
   `drop function if exists public.claim_auth_email_hook_delivery(text, text, text);`
   `drop table if exists public.auth_email_hook_deliveries;` — **export the table first**; dropping it discards delivery history.
4. Remove `SEND_EMAIL_HOOK_SECRET`.
5. Record the rollback and its reason in this packet.

### 6a. Rehearsal status — required before approval

A written rollback plan is not evidence that rollback works.

| Half | Status | Evidence |
|---|---|---|
| Database (table, claim function, health view, anon denial) | **REHEARSED** on postgres:15 | `scripts/rehearse-auth-hook-rollback.sh` — 9/9 checks, `RESULT: DATABASE ROLLBACK REHEARSED`, exit 0 |
| Hook URI/secret restore (dashboard) | NOT RUN | must be rehearsed against **staging**: record current values, repoint to the staging receiver, restore, confirm signup path returns to the prior state |

Reproduce the database half (never against production):

```bash
PGCONNECT_TIMEOUT=5 DATABASE_URL=postgres://user:pass@host:port/scratch \
  bash scripts/rehearse-auth-hook-rollback.sh
```

The script applies the migration, asserts the objects exist and that `anon`
cannot execute the claim function, runs the rollback DDL, then asserts every
object is gone. It exits non-zero on any failure.

Gate: **both halves** must be recorded here before production approval. The
database half is proven; the hook half is not, and cannot be proven without
staging access.

## 7. Known risks accepted only with this packet complete

| Risk | Mitigation |
|---|---|
| Duplicate auth email | Claim per `(webhook id, recipient)`; retries suppressed 10 min. Exposure: ledger write failure + retry after 10 min. |
| Ledger unavailable | Receiver still sends (signup is not blocked) but dedupe is off; visible as `ledgerWrite:'failed'` and in the health view. |
| Provider outage | `502`, so GoTrue retries; the user sees a failure rather than a silent no-email. |
| Hook misconfigured after repoint | Signup and recovery fail again; §0 rollback reference restores the previous state. |

## 8. Approval

| Role | Name | Decision | Date |
|---|---|---|---|
| Independent reviewer | | | |
| Owner | | | |

Not approved until this table is filled, every §1–§4 row carries evidence, and
§6a records a rehearsal of **both** rollback halves.
