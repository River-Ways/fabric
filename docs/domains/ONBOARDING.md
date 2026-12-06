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

**Notifications:** the transactional `welcome` template is enqueued once by `staff_owner_welcome_email` when the canonical business-creation RPC inserts the owner staff row. The trigger resolves the recipient from `auth.users`, uses the canonical `queue_email` ledger, and is best-effort so mail infrastructure can never roll back workspace creation. Existing businesses are not retroactively emailed. Email-service deployment, Resend secrets/domain verification, fanout configuration and delivery evidence remain explicit environment/approval gates; a queued row is not proof of delivery. Staff invitations now have a guarded `queue_invite_email` RPC using the canonical `invite` template and email_events fanout. The function accepts only a pending invitation created by the authenticated inviter, derives recipient and business identity from the server-side invite row, and member-readable email ledger policy excludes invite-template payloads because they contain a bearer URL. The same migration removes the legacy invites SELECT policy's unconditional `OR TRUE` and restricts pending-invite token visibility to active owner/admin/manager roles in the invite's business. The UI still copies the join link as a fallback; sender configuration, actual delivery and webhook evidence remain environment gates.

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


## Unified signup, invitation and recovery contract (2026-12-06)

- New owner signup paths converge on the same guided /onboarding wizard, whether Supabase returns an immediate session, the user confirms email, or the user completes OAuth. Signup and AuthCallback do not create businesses independently.
- The submitted business name, full name and industry are carried as non-authoritative auth metadata to prefill the wizard. The canonical authenticated create_business_and_owner RPC remains the only business-creation boundary.
- The wizard saves non-secret setup progress under a key scoped to the authenticated user. Drafts expire after 30 days, malformed drafts are discarded, and successful creation/already-member recovery clears the draft. No password, session token or invitation token is persisted in the draft.
- Invitation confirmation callbacks return to /join/:inviteId; they do not enter owner onboarding. The join page accepts an invitation only for the invited email through accept_invite. Existing members can sign in and return to the exact invitation route; that route is allowlisted only for a canonical UUID, never as an arbitrary redirect.
- Invitation bearer tokens are carried in the verified callback URL or, for an existing-account OAuth return, briefly inside the validated same-tab sessionStorage redirect. They are never copied to persistent localStorage. Server-side invite validation, expiry, role assignment and membership remain authoritative.

### Additional acceptance scenarios

7. Email/password signup with immediate session and with email confirmation both reach the same wizard; business details are prefilled and are not created before the wizard is completed.
8. OAuth signup reaches the same wizard and retains the safe post-auth destination.
9. A verified invitee returns to the invitation acceptance page, and the accept_invite RPC is called only for the email address bound to the invitation.
10. An existing account can sign in from an invitation and return to /join/:inviteId; external, malformed and non-UUID redirect targets are rejected.
11. A refresh or interrupted browser session restores the same user's non-secret onboarding draft; another account cannot read that draft through the app's scoped key.
12. Invitation tokens are not written to localStorage, and invitation acceptance failures remain visible and retryable without discarding the auth session.


13. The selected first-win goal is translated into one contextual next action on business home (visibility → reports, sales → lead capture, operations → task, finance → finance, people → team). The CTA requires both active tool access and the matching entitled/ready module, and falls back to the business overview when either boundary is unavailable; the suggestion is dismissible and creates no sample records.


14. The selected appearance preset is applied to the authenticated workspace shell using validated CSS tokens and an account-scoped local preference. This is a device-local appearance choice, not a substitute for workspace business branding or cross-device preference sync; those remain separate settings/environment work.


15. A welcome event is enqueued once for a newly inserted owner staff row through the canonical email ledger, with a duplicate guard; email delivery failure does not roll back business creation. Existing customers receive no retroactive email. Verify queued, sent, delivered and failure states separately in the environment after the email service is configured.


16. Tool coachmarks are shown at most once per authenticated user and tool, are dismissible, avoid unverified automation claims, and are positioned above mobile navigation. The dashboard uses the first-win guide instead of stacking a second coachmark.


## Implementation closeout status (2026-12-06)

The implementation below is prepared in draft PR #922 and is not yet merged or certified.

| Workstream | Code status | Remaining proof |
|---|---|---|
| Owner signup convergence | Implemented: immediate-session, email-confirmed and OAuth paths enter the same wizard | Execute signup and email-confirmation E2E against the target Supabase project |
| Workspace creation | Single canonical frontend caller retained | Confirm create_business_and_owner exists in the target database; test tenant isolation and rollback/retry |
| Event-bus relationship writes | Forward-only migration restores trusted no-JWT internal writes while retaining authenticated membership checks and revoking anon/PUBLIC execution | Re-run the cross-module journey matrix and independently review the security boundary before any Supabase application |
| Public booking tenant boundary | New RPC-only read/write path; anonymous table privileges revoked; public page exposes only business display name, active service fields and busy intervals | Fresh migration-chain, anonymous privilege, RPC authorization and real public booking journey must pass before Supabase application |
| Interrupted setup recovery | Account-scoped draft, expiry, sanitization and cleanup implemented with unit tests | Execute tests and verify refresh/re-auth recovery in a browser |
| Invitation acceptance | Verified callback returns to the invitation; existing-account return and invited-email check implemented | Test new invitee, existing invitee, wrong-email, expired/revoked and cross-tenant cases against Supabase |
| Staff invitation delivery | Guarded queue_invite_email RPC derives recipient/business/inviter from a pending invite created by the caller; invite bearer URL is stored only in an invite-template email event excluded from member-readable ledger policy; UI retains manual link fallback | Verify sender configuration, email-service fanout, Resend delivery/webhook, expiry/revocation and no token disclosure end to end |
| First meaningful action | Goal-specific, access-aware guide and per-tool coachmarks implemented | Verify a real first workflow using real customer data; confirm mobile and assistive-technology behavior |
| Appearance | Three validated account-scoped local presets applied to the workspace shell | Full theme preferences, cross-device sync and business branding remain separate work; verify contrast across all launch surfaces |
| Relationship continuity | Source-backed Wrapped, Promise Keeper, relationship-care, recognition and Moments primitives are prepared separately in draft PR #920 | Integrate source adapters, consent/review UX and tenant-safe persistence; PR #920 remains unmerged and unverified |
| Welcome communication | Best-effort enqueue migration prepared; no retroactive send; confirmed-email and new-business guards | Apply only after explicit approval; deploy email service and sender configuration; verify queued, sent, delivered, retry and failure states |
| CI and certification | Unit tests added; partial CI evidence available | Required checks must finish green; regenerate and commit contract/governance manifests; resolve the operationalization drift gate; run local typecheck/build and the target CircleCI workflow |
| Production onboarding | No production changes made | Explicit approval for migration/deployment and a supervised real-customer journey |

**Stage exit rule:** do not mark onboarding closed until the owner signup, verified email, workspace creation, invitation acceptance, tenant-boundary tests, first real workflow, accessible/mobile experience and transactional communication evidence have all passed. A queued email event, a draft PR or an unexecuted test is not completion.


17. The onboarding wizard asks for an optional first-win focus alongside industry. The choice is validated, included in the resumable draft and saved to non-authoritative user metadata; the home guide appears only when the value maps to a known goal. Transient pre-signup profile context is kept in same-tab session storage for OAuth continuity, not persistent browser storage.
18. Consent preferences use the versioned avenize_consent_preferences_v2 key. Existing visitors are asked to confirm their choices again rather than silently migrating an older browser-storage record; marketing tracking remains denied until consent is explicitly granted.

19. Staff invitations use the canonical transactional email queue. Invite bearer tokens are removed from direct table access and member-readable email payloads; authorised owner/admin/manager RPCs list safe metadata and retrieve one link on demand, while the email service resolves the token server-side. Delivery still requires configured sender credentials and sent/delivered evidence.
