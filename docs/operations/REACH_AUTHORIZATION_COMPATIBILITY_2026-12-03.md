# Reach Authorization Compatibility Audit — 2026-12-03

## Scope

This report compares the repository authorization contract with the live
Supabase authorization contract for the routes in the Reach navigation group.
It is an investigation record, not a production remediation plan.

- Original audit checkout: `6594174` (Support branch; separate evidence ledger)
- Review branch: `fix/reach-module-gate-resilience`
- Review branch baseline: `origin/main` at `ee85366`
- Client reliability fix on the review branch: `2396d31`
- Canonical list-shape compatibility fix on the review branch: `cc65821`
- Live access: read-only queries through the configured database connection
- Production writes: none
- Production deployments: none

The live sample below used one existing staff/business pair. No personal data,
business names, or identifiers are reproduced here.

## Contract matrix

| Object | Repository contract | Live contract | Client handling | Consequence |
|---|---|---|---|---|
| `can_access_module(uuid,text)` | Table: `can_access, entitled, ready, min_tier, current_tier`; unknown module fails closed; readiness is part of the decision | `jsonb`: `{can_access, entitled, ready}`; reads `business_entitlements.features`; missing feature defaults to `true`; readiness is always reported `true` | Accepts an object or a one-row array | Shape compatible. Semantics are not: live is fail-open for missing feature keys and does not enforce readiness. |
| `list_accessible_modules(uuid)` | Table: `module_key, ready, entitled`; no `can_access` column | Table: `module_key, can_access, entitled, ready`; hardcoded 25-key list; all `ready=true` | Now accepts both shapes; when `can_access` is present it must be true | Before `2aff266`, applying the canonical migration would have produced an empty navigation because `can_access` was undefined. |
| `get_current_membership()` | Fail-closed on both `active` and `is_active` | Older `COALESCE(is_active, active, true)` semantics | Reads table rows | Shape compatible. Live is less strict about half-deactivated rows. |
| `get_current_accessible_businesses()` | Explicit membership rows; active staff | `staff.active = true` plus organization scope | Reads table rows and joins business names | Shape compatible. Legacy rows with `active` null may be omitted from the switcher. |
| `module_plan_tiers` | Seeded for the module catalog | Only `discovery` present | Not queried directly | Live gate does not use it; repository gate would. |
| `module_status` | Seeded readiness for the module catalog | Only `discovery` present | Not queried directly | Live gate ignores readiness; repository gate would fail closed. |

## Live observations

For the sampled staff/business pair:

- `can_access_module` returned `{can_access:true, entitled:true, ready:true}` for
  `crm`, `projects`, `chat`, `knowledge`, `approvals`, `tasks`, `discovery`,
  `support_tickets`, and `meetings`.
- `list_accessible_modules` returned 25 modules.
- The 25-key live list excludes `discovery` and `support_tickets`.
- `module_plan_tiers` and `module_status` each contain only `discovery`.
- `can_access_module` therefore allowed `discovery` and `support_tickets` by
  direct call even though they were absent from the navigation list.

## User-visible consequences

1. **Navigation vs direct route can disagree.** A non-privileged user may not see
   `Discovery` or `Support` in Reach because the live list omits them, while a
   direct route can still pass the live `can_access_module` check.
2. **Readiness is not enforced live.** A module the repository would mark
   not-ready can be opened in production because the live gate reports
   `ready=true` unconditionally.
3. **Missing feature keys are allowed live.** A feature key absent from
   `business_entitlements.features` is treated as entitled. This is the
   opposite of the repository's fail-closed unknown-module behavior.
4. **Canonical migration would change navigation behavior.** The repository
   list function omits `can_access`; the client originally required it. The
   `cc65821` compatibility fix prevents that specific empty-navigation failure.
5. **The cache defect can still produce a false denial.** A transient error from
   either live RPC is now retryable and is no longer cached as a denial, but a
   real RPC failure can still temporarily show the access-error state.

## Incident relevance

This report does **not** establish the Reach incident root cause.

- The sampled live gate returned `can_access:true` for the Reach modules tested.
- No failing URL, role, business, deployment SHA, console output, or network
  trace was available.
- The live/client drift is real and security-significant, but it does not by
  itself explain a page-level runtime failure.
- The reproduced client cache defect remains a candidate only if the production
  gate request actually errored. A hard reload restoring access would support
  that hypothesis; it would not prove it.

## Remediation proposal — not applied

Do not replace live functions with repository definitions blindly. The live
contract is fail-open and may be relied on by current customers.

Recommended sequence after owner approval:

1. Decide the intended entitlement semantics for missing feature keys.
2. Decide whether readiness must block access or only hide navigation.
3. Inventory existing customer entitlements before changing defaults.
4. Reconcile `module_plan_tiers` and `module_status` with the full module catalog.
5. Align `list_accessible_modules` return shape and key list across repository,
   live, and client.
6. Add a compatibility test for both the canonical and live shapes.
7. Apply through the approved migration/deployment workflow with rollback and
   customer-impact verification.

No production function, taxonomy row, grant, or policy was changed by this
audit.
