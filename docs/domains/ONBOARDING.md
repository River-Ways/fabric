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

### Invitation security and email-confirmation continuity

- `get_invite_info` is authenticated-only. Anonymous invitees must not call it or
  depend on public disclosure of the invited business, role, or email address.
- An anonymous invitee enters the email address they were invited at, creates an
  account, and verifies that address. The opaque 256-bit invitation token travels
  through the same-origin `/auth/callback?token=...` redirect.
- The auth redirect wrapper preserves query parameters only from the same runtime
  origin and exact callback path; cross-origin redirects are rejected.
- The callback accepts Supabase `token_hash` verification for signup and recovery
  when the Auth email templates are configured to send that parameter. The
  standard PKCE `code` path remains origin-scoped; cross-device confirmation is
  not certified until the deployed Auth template and a real confirmation journey
  are verified together.
- After the callback restores the authenticated session and passes the MFA gate,
  `accept_invite` is the sole authority for token validity, one-time use, invited
  email matching, seat limits, business membership and role assignment.
- The additive migration `20261205180000_restore_invite_seat_enforcement.sql`
  restores the missing `invites.used_at` column and enforces plan seats inside
  the SECURITY DEFINER RPC. Do not release the invitation UI before this
  migration has passed database CI and has been explicitly approved for production.
- Existing users sign in with a safe `/join/<64-hex-token>` return destination;
  they must not be redirected into new-workspace onboarding.
- Browser-stored invitation tokens are recovery hints only. Never trust stored
  business names or roles, and never use client state to grant membership.
- The current custom MFA challenge is enforced by the application UI. It is not
  equivalent to server-enforced Supabase AAL2: the current `accept_invite`
  SECURITY DEFINER RPC checks authentication, invited email and seat limits,
  but does not itself require AAL2. Do not certify MFA as a backend security
  boundary until native MFA/AAL2 enforcement is implemented and safely migrated
  for existing enrolled users.
- New workspace owners and accepted invitees are queued a transactional
  notification through `queue_email`. Queue/delivery failure is non-blocking;
  actual delivery still requires the email-service worker and provider setup.
- Treat queue acceptance as distinct from delivery. Release verification must
  confirm an `email_events` row advances through `sent` and `delivered`, with
  the Resend webhook updating the ledger.
- Production fanout and scheduled recovery require the secure
  `app.avenize_service_key` and `email_service_cron_secret` settings. Never
  place either value in source control or expose it in diagnostics.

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
