# Customer One — assisted onboarding runbook

**Purpose:** safely onboard one real customer while the broader self-serve, acquisition, and payment launch gates remain open. This is an operator-assisted path, not a declaration that public launch is certified.

**Release boundaries:** do not merge this PR, deploy, apply a production migration, change production secrets, run a payment, or bulk-import customer data as part of this runbook. The operator performs any customer-facing production actions in the approved product flow.

## Current evidence and limitations

- Production contains the canonical `create_business_and_owner(text,text,text,text)` RPC. It is a `SECURITY DEFINER` function, requires `auth.uid()`, and is executable by `authenticated`; anonymous execution is denied.
- Production has user-scoped RLS on `user_workspace_selections` and `onboarding_progress`. The policies bind rows to `auth.uid()`.
- **Unresolved production tenant-isolation risk:** authenticated currently has table-level UPDATE on `staff`, including `business_id` and `user_id`. The `staff_self_update` policy checks only `user_id = auth.uid()`, while the existing trigger protects role/member-kind but not tenant or auth identity. The proposed `20261203200000_staff_tenant_identity_immutability.sql` migration rejects changes to staff `id`, `business_id`, and `user_id`, with a negative regression test. It is not applied to production. Until approved and applied, do not certify strong tenant isolation or treat Customer One as fully safe for sensitive business data.
- **Second unresolved production tenant-isolation risk:** authenticated owners/admins can update `businesses.organization_id`; the current structural trigger checks authority over the source business but not group-owner/admin authority in both source and destination organizations. The proposed `20261203210000_business_organization_transfer_guard.sql` requires group-level authority in both organizations and enforces same-organization parent links. It is not applied to production.
- The current production database has no `create_default_channel` function/trigger and no `#general` channel. The proposed PR migration creates the default public `#general` channel and adds the owner to it inside the canonical onboarding transaction. It is not deployed yet. Do not promise or rely on Chat for Customer One until the migration is approved, applied, and the owner membership is verified.
- Production organization defaults currently resolve to NG / NGN / Africa/Lagos. The current production business default is USD, and operating country/timezone may remain unset. The proposed PR migration corrects future business creation but has **not** been applied.
- The current production business-default trigger seeds Nigeria VAT at 7.5% without checking the business country. The proposed PR migration changes this to NG-only; it has **not** been applied. Until then, verify the business country, currency, timezone, and tax configuration before any finance or invoicing workflow.
- Fresh email/password signup, email-confirmation delivery, and welcome-email delivery have not been independently verified. A recent OAuth login was observed, but that does not prove first-time OAuth signup. Do not describe either path as certified until a new customer completes it.
- The automated email recovery cron is not fully configured in Vault; the active transactional templates did not include a welcome template in the read-only production check. Use a human-sent welcome and support message until delivery is proven.
- The PR preview previously failed its environment preflight because the Vite Supabase URL and publishable/anon key were not configured in the preview environment. No preview deployment was verified.
- Production Supabase security advisor returned no critical findings, but reported security warnings that require a broader function-permission and Auth configuration review. Leaked-password protection is currently disabled.

## Before the customer session

1. Confirm the customer is the intended workspace owner or an invited member. Do not ask an invited team member to create a second business.
2. Use a clean browser profile and the real customer identity. Do not use a fake production account or reuse another customer's session.
3. Test the chosen sign-in route with the customer present. For email/password, require receipt and completion of the confirmation email. For OAuth, verify that a first-time identity reaches onboarding and a returning identity reaches its existing workspace.
4. If confirmation or callback fails, stop and use the approved support/recovery process. Do not bypass verification, manually insert identity/membership rows, or share credentials.
5. Confirm the customer understands that this is an assisted first-customer onboarding while wider launch certification remains in progress.

## Owner onboarding sequence

1. Customer completes authentication and reaches the canonical onboarding flow.
2. Customer creates the business through the product's canonical onboarding action. Never create the owner by direct table inserts.
3. Confirm the business, owner staff membership, and organization membership exist and belong to the authenticated customer. Also verify the default public `#general` channel exists and the owner is a member before enabling Chat; current production has no default channel creation path.
4. Complete the profile, industry, appearance, and workspace-tool selection steps. Confirm the selection persists after a page refresh and a fresh login.
5. Open workspace settings and explicitly confirm operating country, base currency, timezone, and locale with the customer. Do not infer these from the operator's location.
6. Inspect tax configuration before using invoices, expenses, or reports. Ensure the active tax regime and rates match the customer's jurisdiction. Do not issue an invoice if tax configuration is unknown or wrong.
7. Confirm the dashboard loads the customer's own workspace data and does not show another tenant's records.
8. Complete one low-risk core workflow with customer-approved test content (for example, create and complete a task). Verify it remains visible after refresh.
9. If team collaboration is required, invite one customer-controlled address with the minimum appropriate role. Confirm the invitation is tenant-scoped and that the recipient joins the intended workspace.
10. Send the customer a human-written welcome/support message with the sign-in URL, first-use guidance, support contact, and a reminder never to share passwords or one-time codes.

## Stop conditions

Stop the session before entering real financial data, importing records, or inviting more users if any of these occur:

- authentication, confirmation, or callback is unreliable;
- business creation or membership resolution fails;
- the business is attached to the wrong organization or owner;
- country, currency, timezone, or tax configuration is wrong or unknown;
- workspace selection does not persist;
- staff tenant or auth identity immutability has not been repaired and certified;
- business organization transfers are not restricted to authorized group owners/admins;
- dashboard data appears to cross tenant boundaries;
- a core workflow fails or data disappears after refresh;
- an invitation exposes another tenant or grants a role the owner did not approve.

Record the exact symptom and evidence without copying customer secrets or personal data into issues or logs. Escalate the defect; do not work around it with direct database writes.

## Billing and launch scope

- Keep the customer on the agreed free/assisted plan until the live payment lifecycle is independently verified.
- Do not collect payment through an unverified checkout path or manually grant paid entitlements.
- The full Client Payment Gate remains the requirement for paid self-serve launch and mass acquisition. Completing this assisted onboarding does not mark that gate green.
- Do not import sensitive or bulk business records during the first session. Start with the minimum customer-approved data needed to demonstrate value.

## Evidence to close Customer One

Record PASS / FAIL / NOT TESTED for each item, with timestamp and non-sensitive evidence:

- [ ] New-customer authentication route completed by the actual customer
- [ ] Email confirmation or first-time OAuth path verified (whichever was used)
- [ ] Canonical business creation succeeded
- [ ] Owner identity and organization/business membership confirmed
- [ ] Default `#general` channel exists and owner membership confirmed before Chat is used
- [ ] Country, currency, timezone, locale, and tax settings confirmed with customer
- [ ] Workspace/tool preferences persisted across refresh and re-login
- [ ] Dashboard tenant boundary and real-data empty states checked
- [ ] One core workflow completed and persisted
- [ ] Team invitation tested, if required
- [ ] Human welcome/support message sent
- [ ] Customer knows the support and account-recovery route
- [ ] No unapproved payment, production migration, direct database write, or bulk import occurred

**Verdict:** Customer One is onboarded only when the customer completes the required flow and the evidence above is recorded. This does not certify general availability, automated email delivery, paid checkout, or mass marketing.
