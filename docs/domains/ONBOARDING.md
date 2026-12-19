# DOMAIN: ONBOARDING

**Purpose:** take a verified user to an operating business — business created,
organization seeded, tools selected, guidance started — with zero dead ends.

**Responsibilities:** business creation (create_business_and_owner — the ONLY path;
direct inserts blocked by design), profile capture (job title feeds function
derivation), theme, industry (seeds tool defaults), tool selection
(user_workspace_selections), invite acceptance (join flow), activation guidance.

**Entities:** businesses, staff, organizations/organization_memberships,
user_workspace_selections, invites.

**States:** the membership state machine (IDENTITY.md) drives routing; onboarding
itself is a stepper (Business → Profile → Theme → Industry → Tools → Ready).

**User flows:** new signup → onboarding → /app; invited member → join → /app
(member_kind carried from invite; owner never invitable); existing member visiting
/onboarding → redirected to /app (never re-onboarded); already-belongs RPC error →
refreshStaff + /app (recovery, not failure).

**Permissions:** create_business_and_owner is SECURITY DEFINER, authenticated-only,
anon-revoked; repeat-onboarding guarded.

**Database:** zzz_auth_protocol_repair.sql (fixed org link + staff.email NOT NULL +
#general channel join ordering); 100_workspace_personalization.

**APIs:** createBusinessAndOwner wrapper (4-arg canonical + drift fallback +
array/object/scalar normalization + already-member recovery).

**Events:** onboarding.completed → platform_activity_events; onboarding_complete
usage event (steps_reached, duration_seconds, industry).

**Notifications:** welcome email (transactional templates).

**Analytics:** onboarding_funnel (per business), onboarding_conversion (builder-only).

**AI interaction:** feature_discovery + trial_assistance pick up from the selected
tools post-onboarding.

**Failure states:** RPC missing (undeployed) → honest "not configured" message (never
a loop); transient staff read → retry; error state never logs out.

**Recovery:** refreshStaff + navigate; re-running onboarding for an existing member
is a no-op redirect.

**Security:** no anonymous business creation; industry/theme are display fields,
never authorization.

**Accessibility:** stepper is keyboard navigable; labeled fields; focus management
between steps.

**Performance:** single RPC for business creation; tool selection persisted
best-effort after success (never blocks the transition).

**Tests:** authProtocol suite; onboarding funnel self-instrumentation tests.

**Definition of Done:** a new user reaches /app with a business, owner staff row,
#general membership, and selected tools — verified end-to-end (e2e-production.sh).


## Guided entry and persona-aware home (2026-10-15)

The signup front door asks what brought the visitor to Avenize before showing the
workspace-creation form:

- **Set up a workspace** continues into the existing canonical account/business
  setup flow.
- **Join my organization** explains that the person must open an organization
  invitation; the invitation, not a self-selected persona, determines membership.
- **Continue to my workspace** takes a returning user to sign-in.
- **I'm still exploring** offers a choice between workspace setup and joining.

This is an interaction choice, not an authorization signal. Never accept a role,
business ID, organization ID, functional access or entitlement from this choice
as proof of authority. Existing invitations must continue through `/join/:inviteId`
and the canonical `accept_invite` boundary. Existing users must continue through
AuthContext's membership state machine and safe post-login redirect.

The dashboard's introductory identity is derived from verified staff membership
and available functional tools: owner/admin → business overview; manager/team lead
→ team workspace; finance/HR/sales/project job-title cues → a relevant workspace
only when its corresponding tool is active; otherwise → personal work. This is
progressive presentation only: RLS, role checks, plan entitlements and server-side
membership remain authoritative. Do not use job title or the selected entry path
to grant access.

### Acceptance scenarios

1. A new workspace creator reaches the existing signup and canonical
   `create_business_and_owner` path; existing redirect, attribution, email
   verification and OAuth callback behavior remain intact.
2. A team member is clearly directed to an invitation and is never asked to
   create a separate business merely because they are new to Avenize.
3. A returning member reaches sign-in and lands in the membership-resolved
   workspace, preserving MFA, passkeys, session recovery and safe redirects.
4. Owner, admin, manager, team lead, finance, HR, sales, project and ordinary
   staff see relevant home framing, but cannot obtain capabilities by changing
   their job title, local storage or entry choice.
5. Keyboard and mobile interaction can select every path; back navigation is
   available from sub-screens; copy is plain language and the flow has no dead
   ends.
6. Run `npm run typecheck`, the focused entry-choice unit test, existing auth
   and onboarding tests, UI contract/constitution gates, then the full local
   verification route. Verify deployed behavior separately before release.


## Adaptive entry, onboarding and invitation continuation (2026-12-18)

The product front door uses separate, explicit journeys:
- **Returning user:** sign-in, with a small secondary link to account creation.
- **New owner:** sign-up, then the canonical owner onboarding flow.
- **Invited member:** invitation review and role-aware welcome at `/join/:inviteId`; the invitation remains the authority for organization and membership.

Owner onboarding asks for the first business priority and initial team size. Team-size choices are revealed after a first priority is selected. The tool catalogue is initially filtered using the selected industry and first priority; the user can always choose **Explore all tools**. These choices improve presentation and recommendations only. They never grant roles, permissions, entitlements or access.

Invited-member continuation:
1. Validate the invitation through the existing server-backed invitation lookup.
2. Show the organization and server-assigned role only after the invitation is valid.
3. Let an existing account sign in with the invitation context preserved; let a new account sign up against the invited email.
4. For email-confirmed signup or OAuth, carry the one-time invitation token in the callback URL and keep it in memory only.
5. After session verification and any required MFA, call the canonical `accept_invite` RPC. The RPC remains authoritative for expiry, revocation, email binding, membership and role.
6. Refresh canonical membership and enter the workspace. If the token is invalid or expired, explain that a new invitation is needed.

Invitation tokens must never be stored in localStorage or other persistent browser storage. Temporary pre-signup context is tab-scoped; legacy persistent onboarding and invitation values are purged. Cookie consent is a distinct, non-authentication preference and may persist so the user's consent choice is respected.

A role-aware welcome sentence may help explain the invited member's likely work focus, but must not infer or grant access. Workspace role, membership and RLS remain authoritative. A user joining a second workspace must retain existing memberships.

### Additional acceptance scenarios

7. Email-confirmed invite signup accepts the invitation from the callback without falling into owner onboarding.
8. Existing-account password sign-in and OAuth sign-in preserve the invitation through MFA and accept it only after verification.
9. Expired, revoked, wrong-email and already-used invitations do not expose organization details or create membership.
10. No bearer invitation token or temporary onboarding state is written to persistent browser storage.
11. A changed first priority or industry updates recommended tools; manually selected tools remain visible; **Explore all tools** exposes the complete catalogue.

## Ease promise and first-use acceptance (2026-12-18)

Avenize setup and everyday use must be self-explanatory. A customer must not need
a consultant, implementation agent or paid setup service to configure and use
the standard product. There are no setup or implementation fees. Optional
paid add-ons, if offered, must be clearly priced and must not be required to
understand or operate standard features.

### Five-minute first-use target

A first-time user with no prior Avenize experience must be able to:

1. Enter a usable workspace through the standard owner onboarding path.
2. Add a customer using the simplest supported customer-creation flow.
3. Create and assign a task to themselves or an eligible team member.

The customer-add and task-assignment portion must complete in under five minutes
without assistance. Record the starting state, completion time, errors, abandoned
steps and whether any help was needed. Do not count developer familiarity,
pre-seeded customer/task data, or staff intervention as successful completion.

This is a product acceptance target, not a marketing claim until independently
tested with first-time users. Test owner and invited-member journeys separately;
the invited-member journey must respect the invitation's server-authoritative
role and permissions. AI assistance may clarify or summarize, but the core
journey must remain understandable and completable without AI.
