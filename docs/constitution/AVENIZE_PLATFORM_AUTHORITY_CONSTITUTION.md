# Avenize Platform Authority Constitution

**Status:** Constitution · **Version:** 1.0 (2026-12-23)
**Hierarchy position:** subordinate to `docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md`;
sibling of `AVENIZE_CONTRACT_CONSTITUTION.md` and `AVENIZE_EXCELLENCE_CONSTITUTION.md`;
superior to every architecture document, migration and line of code touching the control plane.
**Scope:** the Platform Command Centre and every River Ways operator surface ·
**Authoritative boundary:** the database

This constitution governs who may do what inside Avenize's own control plane. It exists
because the Command Centre is not an administrative interface — it is the governed
operating system through which River Ways controls Avenize. Every action taken there must
have an accountable actor, an explicit authority, a permitted target, a verified outcome
and an auditable record.

The articles below are **permanent**. They are not implementation preferences and may not
be relaxed for convenience, schedule pressure or a smaller diff. Each one is enforced by
code, and each one names the test that fails if it is removed.

---

## Article I — Employment is not authority

A River Ways position, department, headship or job title confers **no** authority.

Authority exists only as a live permission grant:

```
platform_employees.employment_status = 'active'
  AND platform_permission_grants.revoked_at IS NULL
  AND (platform_permission_grants.expires_at IS NULL OR expires_at > now())
```

* An employee record is an identity, not a permission.
* A department is a grouping of work, not a bundle of rights.
* A department head sees that department's work and holds nothing else.
* `platform.owner` implies every scope, but is itself owner-only: only an owner creates
  an owner, and the last owner cannot be removed.

**Fails if removed:** `tests/database/65_platform_workforce_authorization.sql` G1/G2,
`66_platform_delegation_adversarial.sql` G1/G2/G14, `67_platform_identity_state_boundary.sql`
G3/G4.

---

## Article II — Delegation is not impersonation

No mechanism in this platform lets one person act as another. There is no "view as", no
shared operator account, and no borrowed identity.

* A delegate authenticates as themselves; `platform_admin_audit.actor_email` is their own
  work address, and `platform_scope_denied` records their own identity.
* Accountability is answered by the audit trail plus the per-employee evidence view —
  never by a shared login.
* If a support-view capability is ever built, it is a separate authority, separately
  granted, visibly marked, time-limited, and recorded as the viewer acting on a subject.
  It is never a silent substitution.

**Fails if removed:** `66_platform_delegation_adversarial.sql` G16 (audit attribution),
G12 (a session cannot outlive its authority).

---

## Article III — Work assignment is not permission

An assignment records the scope the work needs. It does not confer that scope.

A person may hold a work item they cannot execute. They can see it, progress its status,
record a blocker and submit evidence; the underlying operation keeps refusing them until
the scope is granted separately. This is deliberate: it is what stops the work-management
system from quietly becoming a privilege-escalation mechanism.

**Fails if removed:** `66_platform_delegation_adversarial.sql` G5 (a non-supervisor cannot
mutate another department's assignment) and G15 (an assignee cannot approve or close their
own item).

---

## Article IV — Authority is resolved at execution, never cached

Every privileged call resolves the caller's authority at the moment it runs. A revoked,
expired, suspended or offboarded state takes effect on the **next call**, from the same
untouched session, with no re-login required and no cache to expire.

Client code mirrors this: the platform wrappers hold no authority state and do not cache
responses.

**Fails if removed:** `66_platform_delegation_adversarial.sql` G7/G8/G9/G10/G12.

---

## Article V — The interface is never the boundary

Every panel, tab, chip and button is a view over a server decision. The server decides;
the interface displays.

* A read returns `{ authorized: false }` and no payload for a caller without the scope.
* A mutation raises `42501` rather than silently doing nothing.
* A surface is built from what the server returned, never from a hardcoded list of panels.
* Hiding a control is cosmetic. Removing the capability at the database is the control.

**Fails if removed:** `tests/frontend/lib/platformDelegationContract.test.ts` (the
workspace must derive tabs from `workspace.panels`, never call `supabase.rpc` directly,
never consult the owner boolean), plus G11 (direct RPC access) in the database suite.

---

## Article VI — Five separate states, never collapsed

An operator passes through five states. Each is independent, and no state implies the next:

| State | Representation | Grants |
|---|---|---|
| Registered | a `platform_employees` row | a record |
| Invited | `employment_status = 'invited'` | an intention |
| Authenticated | an `auth.users` row for the work address | an identity |
| Active | `employment_status = 'active'` | an employment relationship |
| Authorised | active **and** a live grant | a permission |

A grant issued before activation is inert until activation, and activation alone grants
nothing. Collapsing any two of these states is a security defect, not a simplification.

`invited` currently has no invitation flow behind it — no token, no email, no acceptance.
The test asserts that absence rather than implying otherwise, so the model cannot drift
silently when the flow is built.

**Fails if removed:** `67_platform_identity_state_boundary.sql` G1–G6.

---

## Article VII — Separation of duties is structural

* Nobody approves their own authority.
* Nobody grants a scope they do not themselves hold, except an owner.
* An assignee cannot approve or close their own submitted work; a supervisor must.
* Closed is terminal; reopening is a new item, not a status edit.
* The last owner cannot be removed or demoted.

**Fails if removed:** `65` (self-approval, last-owner), `66` G6 and G15.

---

## Article VIII — Every privileged action is attributable and immutable

Every grant, revocation, suspension, reinstatement, offboarding, department change, work
transition and refusal writes `platform_admin_audit` with actor, action, target, before,
after, reason, outcome and timestamp.

The trail is append-only. It cannot be edited or deleted by any client, and it survives
offboarding, so departure never erases what someone did.

One honest limit, stated rather than glossed: when a function **raises** a refusal,
PostgreSQL rolls the statement back and the denial row goes with it. The `42501` is the
evidence in that case. Persisting it would need an autonomous transaction, which this
database does not have.

**Fails if removed:** `66` G16 (including the assertion that a raise-path refusal leaves no
durable row — a documented limitation, locked so a change is noticed).

---

## Article IX — No production authority is expanded by a review decision

Approving a stage for review does not approve its effect on production.

* No migration is applied to a live database, no deployment is promoted, and no ref is
  pushed to a release branch without separate, explicit approval for that action.
* A candidate is published for review on a dedicated ref, never on the release branch.
* Evidence for a candidate is produced against the exact SHA under review. Abbreviated
  hashes are insufficient: every claim must name the full commit, its tree and its parent.
* Negative controls must restore from the file that *defines* the sabotaged function, and
  restoration must be proven by a clean re-run — not assumed.

**Fails if removed:** the review package (`docs/operations/stage2-review/PROVENANCE.md`)
and every gate above.

---

## Article X — Truthful operational intelligence

A panel that cannot see something says so. It does not render an empty table that looks
like "no problems", and it does not invent a metric to fill a space.

* Unavailable data is unavailable, with the requirement that would make it available.
* A refusal is distinguishable from an absence: "not available to your account" is never
  shown as "nothing to report".
* A capability that is not built is reported as not built, in the product and in the
  delivery record, whichever is less flattering.

**Fails if removed:** `PlatformWorkspace.tsx` renders an explicit refusal for every
unauthorized panel (locked by the frontend contract test); the delivery record's
"still not built" sections.

---

## Amendment

Amending this constitution requires an explicit owner decision and a delivery record that
names which article changed, why, and which test now enforces the new wording. Removing an
article's enforcement without replacing it is a regression, not an amendment.
