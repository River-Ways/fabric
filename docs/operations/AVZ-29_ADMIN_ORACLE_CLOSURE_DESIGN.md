# AVZ-29 — `is_riverways_admin` oracle: closure design

Status: **DESIGN — not authorised, not executed.**
Condition 2 of the owner's five preconditions.

This finding is **not** a migration-convergence issue. It is a live-production
security finding that the provenance analysis surfaced. It is treated separately,
as you directed.

---

## 1. The finding, exactly

Live has **one** function, and it is not the shape the candidate assumes:

```sql
CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  select exists (
    select 1 from platform.riverways_admins a
    where a.user_id = coalesce(p_user_id, auth.uid())
      and a.active = true
  );
$function$
```

Two defects in one function:

1. **Enumeration oracle.** `p_user_id` is caller-supplied. Any authenticated user
   can ask "is user *X* a platform administrator?" for any *X* they can name. It
   returns a boolean, but the allowlist is small and high-value.
2. **`coalesce` masks NULL.** `p_user_id` is nullable and defaults to
   `auth.uid()`. A caller passing an explicit `NULL` is silently evaluated as
   "myself" instead of being rejected. The `coalesce` is not needed: the
   `DEFAULT` already supplies `auth.uid()`.

Measured: the live allowlist holds **1** active administrator.

---

## 2. The trap that invalidates a naive fix

The obvious repair — "drop the parameterised overload, the zero-argument form
covers it" — is **wrong**, and this was proven empirically rather than reasoned
about.

Live has **only** the `(p_user_id uuid DEFAULT auth.uid())` form. There is no
zero-argument function. The zero-argument calls that appear throughout the code
resolve *through the default*:

```
select f();   -- live: resolves to f(p_user_id uuid DEFAULT auth.uid())
```

If the parameterised overload is dropped and the candidate's zero-argument
function is added, **two overloads coexist** — `f()` and `f(p uuid DEFAULT …)` —
and PostgreSQL refuses the call:

```
ERROR:  function f() is not unique
HINT:  Could not choose a best candidate function.
```

Reproduced on `postgres:15` with two functions differing only by a defaulted
parameter. `CREATE OR REPLACE` cannot help: the two signatures are distinct
identity arguments.

**Blast radius if this is got wrong:** 16 of the 18 live functions that reference
`is_riverways_admin` call it with **zero arguments** —
`riverways_activity_feed`, `riverways_admin_overview`, `riverways_error_center`,
`riverways_global_search`, `riverways_security_center`, `riverways_billing_activity`,
`riverways_platform_analytics`, `payment_closeout_report`, `pending_payment_requests`
and others. Every one of them would raise `function is not unique`. That is the
entire Riverways platform console.

So the closure must **not** be "add the candidate's function". It must be "harden
the function live already has, in place".

---

## 3. The real defect is bigger than the oracle

Live's function reads `platform.riverways_admins(user_id)`. The candidate's
zero-argument function reads `public.riverways_admins(email)`.

These are two different allowlists, and on live they disagree:

| Metric | Value |
|---|---|
| `platform.riverways_admins` rows (total / active) | 1 / 1 |
| `public.riverways_admins` rows | **0** |
| Rows present in both | 0 |
| Platform-only | 1 |
| Public-only | 0 |

The candidate's own migration states the platform table is the authority:

> "The live Riverways admin roster is protected in the platform schema and is
> intentionally not exposed through the Data API."

from `20260913000000_control_plane_certification_admin_bridge.sql`, which
provisions admins by inserting into `platform.riverways_admins` and gates itself
on `current_user <> 'service_role'`.

**Consequence:** the candidate's `is_riverways_admin()` reads a table the candidate
never creates and never seeds. On any database built from the chain it returns
`false` for everyone — including the one real administrator. All nine candidate
reader RPCs that gate on it (`riverways_activity_feed`, `riverways_admin_overview`,
`riverways_security_center`, …) would deny every caller.

So the candidate does not merely fail to fix the oracle. Its replacement would
also **disable** the admin console rather than secure it.

---

## 4. Proposed closure

Harden the existing function in place. Do not add a second overload.

```sql
-- NOT YET AUTHORISED. Single statement, reversible.
create or replace function public.is_riverways_admin(
  p_user_id uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path to 'public', 'extensions', 'auth', 'storage', 'pg_temp'
as $function$
  select exists (
    select 1
      from platform.riverways_admins a
     where a.user_id = auth.uid()
       and a.active = true
  );
$function$;
```

What changes and why:

| Change | Reason |
|---|---|
| `a.user_id = coalesce(p_user_id, auth.uid())` → `a.user_id = auth.uid()` | **Closes the oracle.** The function no longer answers about anyone but the caller. |
| parameter kept, with its default | **Preserves identity arguments**, so the zero-argument calls that 16 live functions make continue to resolve and no ambiguity is introduced. |
| `platform.riverways_admins` kept as the source | It is the live authority and the candidate's own bridge migration says so. |
| signature, `STABLE`, `SECURITY DEFINER`, `search_path` unchanged | No privilege or volatility change. |

The parameter becomes a **compatibility shim that is deliberately ignored**. That
is the point: keeping it preserves the call sites, ignoring it removes the oracle.

### Why not remove the parameter

Because the 16 zero-argument call sites resolve through the default. Removing the
parameter requires *also* removing the defaulted overload, and then re-pointing
every call site — a change to 16 functions instead of 1, with the ambiguity trap
in between. Higher risk for the same security outcome.

### Why not keep `p_user_id` and only reject non-self values

`if p_user_id is distinct from auth.uid() then raise` still lets a caller *learn*
whether the function accepts an id — a weaker oracle, but an oracle. Returning
`false` for a foreign id, without raising, tells the caller nothing they did not
already know about themselves, and cannot be distinguished from "that user is not
an admin". Silent-ignore is the safer shape here.

---

## 5. Verification plan (must be executed, not asserted)

### 5a. Oracle closed

```sql
-- as an authenticated non-admin, with a real other user's id
select public.is_riverways_admin('<some-other-user-uuid>');
-- expect: false, and NOT an error, and NOT true even when the target IS an admin
```

The decisive test is the third: pass the **id of the actual administrator** while
authenticated as someone else. Before the fix that returns `true` (the oracle).
After it must return `false`.

### 5b. Legitimate function preserved

```sql
-- as the real administrator (JWT for the platform admin), zero-argument call
select public.is_riverways_admin();
-- expect: true

-- as an ordinary authenticated user
select public.is_riverways_admin();
-- expect: false
```

This is the half that the candidate's design would have broken. It must be proven
on the live database, because it depends on `platform.riverways_admins` content
that exists only there.

### 5c. No ambiguity introduced

```sql
-- every reader that calls it with zero arguments must still resolve
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosrc like '%is_riverways_admin%'
  and p.proname <> 'is_riverways_admin';
-- expect: 18 (unchanged)

select proname, pg_get_function_identity_arguments(oid)
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and proname='is_riverways_admin';
-- expect: exactly ONE row, (p_user_id uuid)
```

Then exercise at least one reader end-to-end as the administrator
(`riverways_admin_overview()` returning an object, not an error) and as a
non-admin (returning `{authorized:false}`). A reader returning
`function is not unique` is the failure this plan exists to prevent.

### 5d. Service-role bridge unaffected

`control_plane_set_riverways_admin` gates on `current_user <> 'service_role'` and
writes to `platform.riverways_admins`. It does not call `is_riverways_admin`, so
it is unaffected. Confirm by inspection that it still exists and is granted only
to `service_role`.

---

## 6. Residual risk and open questions

1. **Who is the administrator?** This design preserves the current allowlist,
   including its single entry. If that entry is stale, the console is reachable by
   someone who should not have it — a separate access-review question, not a
   migration question.
2. **Should the function exist in `public` at all?** It is `authenticated`-
   callable and `SECURITY DEFINER`. A hardened alternative is to revoke `EXECUTE`
   from `authenticated` entirely and have only `service_role` and the reader RPCs
   call it. That is a larger change (the readers are themselves
   `SECURITY DEFINER`, so they would still work) and is worth considering — but it
   is **not** proposed here, because it changes the privilege surface beyond the
   oracle.
3. **The candidate's `public.riverways_admins(email)` mechanism should be
   reconciled separately.** Two allowlists that disagree is a latent operational
   hazard regardless of this finding. This design deliberately does not migrate
   live onto the candidate's mechanism; that would be a change of authority and
   needs its own decision.

---

## 7. Relationship to Option A

This replaces **step 4** of the Option A draft, which was wrong.

- The draft said: drop the UUID overload, the candidate's zero-arg form covers it.
  **That would have broken the admin console and left the oracle in place.**
- Corrected: harden the existing function in place, keep the signature, ignore the
  parameter.

Steps 1-3 of Option A (the two null-scoping repairs, the `link_entities`
restoration, the two public-pricing grants) are unaffected by this correction.

**Option A is now four changes, not five:** two function bodies repaired, one
function body hardened (not dropped), two grants. No `DROP FUNCTION` at all.
