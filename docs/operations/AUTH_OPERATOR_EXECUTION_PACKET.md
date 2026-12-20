# Authentication — operator execution packet

For the person with staging and Cloudflare access. Results go into
`AUTH_RELEASE_PACKET.md`; this file is the procedure, not the record.

Rules: run against **staging**, never production. One section at a time, and
record the artefact next to each check — a check without an artefact stays
`NOT RUN`.

## A. Cloudflare (2 checks)

1. Workers & Pages → the `avenize` Worker → Settings → Build → **Build command**.
   Expected: `npm run build:cloudflare` (it sets `PUBLISHING=1`).
   Record: a screenshot or the exact string.
2. Same page → whether automatic builds on push are **enabled or disabled**.
   Record: the state, and the release policy it matches.

If the build command is `npm run build`, the publish guard is only enforced when
`WORKERS_CI` is present. Change the command or accept the gap explicitly.

## B. GoTrue compatibility (6 checks, GoTrue v2.200.0)

Point Authentication → Hooks → *Send Email* at a **staging receiver** that logs
the raw body and the three headers (`webhook-id`, `webhook-timestamp`,
`webhook-signature`). Then, for each action — signup, recovery, invite, magic
link, email change — record one captured request.

| # | Record | Where it goes |
|---|---|---|
| 1 | Signed content composition and that the secret matches `v1,whsec_…` | §1 row 1 |
| 2 | The actual JSON keys, per action | §1 row 2 |
| 3 | Whether a secure email change arrives once (both tokens) or twice | §1 row 3 |
| 4 | That `200` + JSON is accepted and a non-200 triggers a retry | §1 row 4 |
| 5 | The observed retry delay (sets the real duplicate window) | §1 row 5 |
| 6 | That the function is invoked with platform JWT verification off | §1 row 6 |

Do not infer any of these from documentation. If a value differs from the
receiver's assumption, stop — that is a code change, not a config workaround.

## C. Integration probes

```bash
BASE="https://<staging-ref>.supabase.co/functions/v1/auth-email-hook"

# 1. unsigned must be rejected
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$BASE" -d '{}'          # expect 401

# 2. correctly signed must be accepted (use the hook secret, same signing as §1.1)
#    then confirm the claim row exists:
psql "$STAGING_DB_URL" -c "select status, attempts from public.auth_email_hook_deliveries order by created_at desc limit 3;"

# 3. replay the same webhook-id: must not send again
#    expect {"skipped":1} and no new provider message
```

## D. The chain, as one result

Run all seven with one real address, then the five failure cases. A break at any
step fails the chain.

| # | Step | Expected |
|---|---|---|
| 1 | Signup submitted | request accepted |
| 2 | Auth email generated | hook invoked |
| 3 | Delivered | message in the real inbox |
| 4 | Link clicked | verify endpoint accepts the token |
| 5 | Callback | application receives the session |
| 6 | Session | authenticated |
| 7 | Access | the right business workspace; another business's data is not readable |

| Failure case | Expected |
|---|---|
| Expired link | usable error, no session |
| Reused link | rejected as single-use, no second session |
| Invalid hook signature | `401`, no email |
| Wrong or absent `redirect_to` | no open redirect; allowed app route only |
| Provider failure | `502`, operator-visible, user not told it succeeded |

## E. Evidence record for the completed session

Produce this once the chain passes. The platform already stores the raw events —
no new schema is needed.

```sql
-- Service role / SQL editor. Replace the timestamps with the test window.
select event_type, success, created_at, business_id,
       metadata - 'email' - 'ip' - 'token' - 'access_token' - 'refresh_token' as metadata_redacted
from public.security_audit_log
where created_at between '<start>' and '<end>'
order by created_at;
```

Record exactly four results, plus the redaction statement:

| Field | Value |
|---|---|
| User identity | user id, or a masked address (`c***@example.com`) — never the full address |
| Business / workspace identity | the `business_id` the session landed in |
| Authorization result | did the session obtain access it should? (yes/no + event) |
| Tenant-isolation result | did a query for a second business return zero rows / `42501`? |

Redaction: no access or refresh tokens, no password material, no full email
address, no raw IP. `security_audit_log` is readable per-user through
`my_security_events(limit)`; the query above is for the operator's own
verification and must not be exported with identifying columns.

## F. Rollback rehearsal (both halves)

Database half (already rehearsed on PostgreSQL 15 — re-run against a database of
the same major version as production):

```bash
PGCONNECT_TIMEOUT=5 DATABASE_URL="$STAGING_DB_URL" bash scripts/rehearse-auth-hook-rollback.sh
psql "$STAGING_DB_URL" -qAt -c "show server_version"   # record next to the output
```

Hook half: record the current hook URI and secret, repoint to the staging
receiver, confirm signup fails as expected, restore the original values, confirm
the previous behaviour returns. Record both states.

## G. Sign-off

| Item | Evidence attached | Initials |
|---|---|---|
| A1 build command | | |
| A2 automatic builds | | |
| B1–B6 compatibility | | |
| C integration probes | | |
| D chain (7) + failures (5) | | |
| E evidence record | | |
| F rollback, both halves | | |
