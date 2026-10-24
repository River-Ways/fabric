# Correction — the channel-policy risk was overstated, and my earlier claim was wrong

Date: 2026-10-24
Supersedes the "channel-policy replacement" risk in
`INDEPENDENT_ADS_GATE_ASSURANCE_2026-10-24.md` and the handover comment.
Read-only against live; isolated PG17 rehearsal for the closure behaviour.

## CORRECTION — the closure is NOT in the approved set

I stated twice, including in the handover to the primary developer, that
`zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` **is in the
approved set** and that applying it would swap live's working policies.

**That is wrong.** Verified against `convergence_plan.approved.json`:

```
channel-related files in approved set: NONE
total approved: 29
```

My own inventory output had already said `NOT IN approved set`. I contradicted
my own evidence when writing the prose. The consequence is that I raised a
migration-regression risk that **the approved set cannot cause**, because the
file is not part of it.

## Consequence — the risk I flagged does not apply to this apply

The concern was: live enforces `channels` / `channel_members` / `messages` with
`is_channel_member`, and the closure would replace those working policies with
`can_access_channel`-based ones, risking a regression.

Since the closure is not in the approved 29, **the approved apply does not touch
the channel policies at all.** Live's current mechanism stays as it is. The risk
should be removed from the blocker list and refiled as a *future* consideration
for whenever that closure is applied deliberately.

I checked live for the leak the closure's header describes, since that is worth
knowing independently:

```
channels SELECT = (type='public' AND business match) OR is_channel_member(id)
```

For a private/direct channel the first clause is false and the second requires
membership, so **the private-channel leak the closure describes is not present
in the current live policy set.** Live also has zero policies referencing
`can_access_channel`. The closure appears to target an older live shape.

## But the rehearsal did surface a real dependency defect in that closure

While rehearsing the closure on an isolated PG17 instance (so the claim was
tested rather than reasoned), it **failed to apply**:

```
ERROR:  function public.is_channel_member(uuid) does not exist
LINE 13:         public.is_channel_member(c.id)
```

The closure's `can_access_channel` is a `LANGUAGE sql` function, so PostgreSQL
resolves its body at `CREATE` time. It calls two helpers:

| Helper | Exists on live | Defined by any repo migration |
|---|---|---|
| `is_channel_member` | yes | yes (`20260924233000_processes_document_sharing.sql`) |
| `is_business_member` | **no** | yes, but only in `zz_rpc_role_authorization_closure.sql` |

`is_business_member` exists on live as **0 functions** and is defined only in
`zz_rpc_role_authorization_closure.sql`, which is **not** in the approved set.

So the channel closure is **not self-contained**: applied against live's current
catalog it fails at `CREATE`. This is not a blocker for the approved apply — it
is a blocker for anyone applying that closure later, and it belongs in the
105-object disposition rather than being left as a footnote.

## Method note

My fixture printed only `tail -5`, which hid the `CREATE` errors and made the
fixture look like it had loaded. The failure only became visible when I ran the
closure with `ON_ERROR_STOP=1`. Same class as the two earlier measurement
artifacts (substring scan, per-transaction throttle trace): a result that looked
conclusive but measured the wrong thing.

## Revised blocker list

| Blocker | Status |
|---|---|
| ~~Channel-policy replacement risk~~ | **Withdrawn** — not in the approved set; no policy change occurs |
| `log_security_event` inoperative | **Stands** — control fails closed, audit blind spot |
| PG17 rehearsal | **Stands** — live 17.6 vs rehearsal/CI 15 |
| `is_business_member` missing on live | **New** — blocks the channel closure specifically, not the approved apply |
| CI runner outage | **Stands** — separate infrastructure blocker |

## Progress on the PG17 rehearsal

A production-shaped instance is now running and matches live's extension set:

| | Live | Rehearsal |
|---|---|---|
| PostgreSQL | 17.6 | 17.4 (`supabase/postgres:17.4.1.075`) |
| pg_cron | yes | yes |
| pg_net | yes | yes |
| postgis | yes | yes |
| supabase_vault | yes | yes |
| pgcrypto, uuid-ossp, pg_stat_statements | yes | yes |

`supabase/postgres` was required: the plain `postgres:17` image lacks postgis,
pg_cron and pg_net, so a rehearsal on it would have been missing exactly the
extensions that make production migrations behave differently.

## Standing

Production frozen; no writes. Paid ads **NO-GO**. PR #619 remains a draft, not
merge-certified.
