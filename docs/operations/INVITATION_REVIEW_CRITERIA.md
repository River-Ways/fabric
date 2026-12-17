# Independent review criteria — invitation acceptance (frozen)

**Status: implementation FROZEN. The author has not modified `accept_invite`.**
Nothing here is authorized for change until a reviewer has assessed it.

Evidence base:

| Artifact | Ref | What it is |
| --- | --- | --- |
| `invites.used_at` repair | `a0c9c61` | production-drift repair; the fresh chain already has the column |
| acceptance suite (single session) | `tests/database/51_invitation_acceptance.sql` | 7 cases incl. expiry, reuse, identity, role |
| concurrency suite (two sessions) | `tests/database/53_invitation_concurrency.py` | 2/2 runs, exactly one winner — **author-run, not independently validated** |

---

## 1. Open defect — raw PostgreSQL error contract

**Observed**, from the concurrency runs:

```
REJECTED 23505: duplicate key value violates unique constraint "staff_business_id_user_id"
```

The race is **safe**: exactly one winner, one membership, one consumed invitation,
no duplicate notifications or business events, in both runs. The guarantee is the
unique constraint on `staff`, so `SELECT … FOR UPDATE` is **not** required and
must not be added.

The defect is the **experience**: the losing caller receives a raw constraint
violation, exposing an internal constraint name to a customer who double-clicked
an invitation.

## 2. Proposed correction — NOT AUTHORIZED, for review only

Scope:

- catch `unique_violation` **specifically** around the staff insert;
- re-raise as a controlled domain error, e.g. *"This invitation has already been accepted."*;
- leave the unique constraint as the concurrency guarantee;
- add no row locking;
- change no signature, grant, search path or authorization logic;
- do not bundle with the entitlement work or with #962.

## 3. The question the reviewer must answer first

> **Can translating this particular `unique_violation` conceal a different
> uniqueness defect?**

A handler keyed on the SQLSTATE alone will absorb *any* unique violation raised
inside the guarded block, including one from a different constraint. Before the
change is acceptable, establish:

1. Which constraints exist on `staff` and which of them can fire inside this block.
2. Whether the handler discriminates by constraint name (`staff_business_id_user_id`)
   or absorbs the whole SQLSTATE.
3. Whether any *other* uniqueness rule (for example a per-business seat cap, or a
   unique index added later) would be silently converted into "already accepted"
   and thereby hidden from operators.
4. Whether the audit trail still records the losing attempt once the message is
   softened.

If the handler cannot name the constraint it expects, it must not be merged.

## 4. Additional review criteria

| # | Criterion |
| --- | --- |
| 1 | `accept_invite` grants, `search_path` and SECURITY DEFINER mode are unchanged by any fix |
| 2 | Identity binding: a different email cannot consume the invitation (case in `51_…sql`) |
| 3 | Expiry and reuse rejection still hold after any change |
| 4 | Role and `member_kind` from the invitation are preserved |
| 5 | Concurrent acceptance still yields exactly one membership — re-run `53_…py` independently |
| 6 | The loser's transaction leaves no residue in `staff`, `notifications`, `business_events`, `channel_members` |
| 7 | `invites.used_at` is written exactly once |
| 8 | The client (`Join.tsx`) can distinguish "already accepted" from "invalid/expired" |

## 5. Author-side status

- No implementation change has been made to `accept_invite`.
- The concurrency runner is committed as **test-only** at `53b22d9`.
- The entitlement rewrite is **uncommitted** and does not belong in this review.

## 6. Process note (self-imposed)

A commit was once made on the wrong branch while a checkout was blocked by
uncommitted changes. Prevention, adopted from now on:

```bash
test "$(git branch --show-current)" = "<expected-branch>" || { echo "WRONG BRANCH"; exit 1; }
git status --short          # confirm the staged set is exactly what was intended
git commit ...
```
