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

## Unified signup and invitation routing (2026-12-04)

- Email/password signup and OAuth both finish through AuthCallback and enter the same guided Onboarding wizard when the user has no business membership.
- Signup metadata (business name, industry, team size and first priority) pre-fills the wizard; AuthCallback does not create a business directly.
- The wizard is the only client entry point for new business creation and calls the canonical create_business_and_owner RPC.
- An invitation token is preserved only on the canonical email-confirmation callback URL (never in browser storage). After email confirmation and any required MFA, AuthCallback calls accept_invite before the generic new-workspace path.
- Existing accounts return to the validated /join/<64-hex-token> route after sign-in. A new invited account accepts through AuthCallback or Join depending on whether email confirmation was required.
- A signed-in user with an active membership in a different business is not silently assigned a second ambiguous staff context; the current AuthContext resolves one active staff record per user.
