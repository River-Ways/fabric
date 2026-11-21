# Independent review of PR #692 — findings, reproduction, remediation

Candidate: `standard/global-engineering-benchmark` @ `37e299c674ee1dd2d56285edaf61047f7fa95da6`
(tree `2b9e5b20d0997ca7c5dc1e5feb5fe660c6df7040`), PR #692, base `main` `f058729d`.

Review performed read-only in a **fresh, independent OpenHands conversation**
(`28f7c65f4a714be886a4a0ceda968bc1`), given only the exact SHA and told to verify
from source. Reviewer reported 6 true positives, 4 reproduced, including two
CRITICAL cross-tenant takeovers.

Every finding below was then **reproduced in this session** on a fresh
`postgres:15` with the full migration chain applied (469/469), using real role
switches (`SET LOCAL ROLE` + `request.jwt.claims`). Nothing is reported as
confirmed on the strength of the reviewer's summary alone.

## Evidence rows

| # | Requirement | Scenario | Result |
|---|---|---|---|
| T1 | Tenant isolation / authorization | Authenticated non-member calls 5-arg `accept_invite` with a foreign tenant's pending invite | FAIL pre-fix (joined as `admin`), PASS post-fix (overload dropped) |
| T2 | Authentication / sessions | Same call with an existing victim email + password hash | FAIL pre-fix (password `ORIGINAL` → `ATTACKER_PW`), PASS post-fix |
| T3 | Database / RLS | Authenticated non-member selects another tenant's `invites.token` | FAIL pre-fix (`SECRET-VICTIM-TOKEN` leaked), PASS post-fix (0 rows) |
| T4 | Verification integrity | Inject unguarded overload / non-`public` schema fn / comment-only marker | FAIL pre-fix (gate PASSED), PASS post-fix (gate FAILs each) |
| T5 | Authorization boundary | `is_business_member(foreign)` with claims set but no `sub`/`role` | FAIL pre-fix (`true`), PASS post-fix (`false`) |

Reproduction commands and raw output are in
`tests/database/49_runtime_authorization_review_regressions.sql` (wired into
`ci.yml`, `avenize-chain-verification.yml`, `verify-local-ci.sh`).

## T1 + T2 (CRITICAL) — legacy unguarded `accept_invite` overloads

Two dead overloads carried no caller check and were anon/authenticated
executable. The 5-arg one held a `PUBLIC` grant, so `anon` inherited `EXECUTE`:

- `accept_invite(text, text, uuid)` — `002_frontend_compat.sql`
- `accept_invite(text, uuid, text, text, text)` — `001_initial_schema.sql`

The 5-arg body does:

```sql
INSERT INTO auth.users (email, encrypted_password, raw_user_meta_data)
VALUES (p_email, p_password_hash, ...)
ON CONFLICT (email) DO UPDATE SET encrypted_password = EXCLUDED.encrypted_password
RETURNING id INTO v_user_id;
INSERT INTO staff (business_id, user_id, name, email, role)
VALUES (v_invite.business_id, v_user_id, p_name, p_email, v_invite.role);
```

Reproduced (fresh chain, `BEGIN … ROLLBACK`):

```
is_member_before = false
join business = c0…cc  staff_id = 69d6…
role_in_victim_tenant = admin
pw_before = ORIGINAL
attacker_exec = true
pw_after  = ATTACKER_PW
victim_staff_row = owner / ceo@victim.test
```

**Fix:** both overloads dropped. The product calls only the canonical 2-arg
form (`src/pages/Join.tsx` → `accept_invite(p_token, p_staff_name)`), which
verifies the invited email against `auth.uid()`. The 2-arg form keeps
`authenticated`; `anon`/`PUBLIC` are revoked.

## T3 (HIGH) — `invites` SELECT policy ended in `OR TRUE`

`001_initial_schema.sql:184`:

```sql
USING (used = false AND expires_at > now()
       AND (business_id IN (SELECT business_id FROM get_current_staff()) OR TRUE))
```

The trailing `OR TRUE` made the tenant predicate dead. Reproduced: a member of
no business read `SECRET-VICTIM-TOKEN`. Chained with T1 this is a two-step
takeover.

**Fix:** replaced with `invites_select_tenant_scoped`, tenant-scoped only. The
join page's token lookup uses the `SECURITY DEFINER` `get_invite_info` /
`validate_invite_token`, which are unaffected.

## T4 (HIGH) — posture gate blind spots

`check_runtime_authorization_posture.py` compared bare names, scanned only
`public`, and matched guard markers as substrings. Three injected unguarded
client-executable functions all passed: an overload of an allowlisted name
(`accept_portal_invitation(text,integer)`), a non-`public` schema function
(`api.hidden_unguarded(uuid)`), and a body that merely *mentioned* a marker in a
comment (`marker_probe()`).

**Fix:** identity is now `oid::regprocedure` (full signature), all client
schemas are scanned (`public`, `api`), and comments are stripped in SQL before
the guard match. Allowlist regenerated as signatures (27 reviewed entries).
Re-verified: each injected probe now fails the gate (exit 3); removing them
restores PASS.

## T5 (HIGH) — `is_business_member` accepted roleless claims

The predicate treated any claim set with no `sub` and a role outside
`('anon','authenticated')` as server-side. An empty/`{}` claim value satisfied
that test, so every function guarded only by `is_business_member` accepted an
arbitrary business id. Reproduced: claims `''` → `is_business_member(<victim>)`
returned `true`.

**Fix:** fail-closed. No `sub` and claims never set → server-side (allow); no
`sub` with an explicit non-client role → service-role JWT (allow); claims set
but roleless → deny; `sub` present → membership only.

## Verification

- `tests/database/49_runtime_authorization_review_regressions.sql` PASS, with a
  NEGATIVE CONTROL that recreates the vulnerable overload and proves the
  cross-tenant join succeeds with it present. Reverting the T5 fix makes the
  suite exit 3 (`TEST FAIL: T5 -- is_business_member passed with roleless
  claims`).
- Suites 47, 48, 49 PASS on the fixed chain.
- Local gate matrix: 65 PASS / 0 FAIL / 1 BLOCKED (`edge functions` — deno not
  installed locally; CI installs it).

## Reviewer status

- Reviewer A (Alibaba Open Code Review): ran in delegation mode.
- Reviewer B (PR-Agent): **BLOCKED** — no model-provider credential in the
  environment. Not substituted with a claim of completion.

These are AI technical reviews, not human sign-off and not a formal GitHub
`APPROVE`. The Ads Gate verdict remains **NO-GO** until the outstanding
owner-credential items are closed.

*This document was created by an AI agent (OpenHands) on behalf of the
repository owner.*
