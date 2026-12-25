# Account deletion processing runbook

**Status:** controlled manual procedure; not yet an automated purge.
**Applies to:** self-service account-deletion requests recorded in `public.account_deletion_requests`.
**Important:** a request is not a deletion. The public flow verifies account-email control, records scope and permits withdrawal. The Riverways Admin queue permits an authorized operator to move a request to `in_review` or `rejected`. It deliberately does not provide a `completed` button.

## 1. Intake and identity

1. Open the Riverways Admin → Privacy Requests queue. The queue is available only to users in the Riverways operator allowlist.
2. Confirm the request is `requested` and the requester completed the email magic-link flow.
3. Confirm the email shown on the request matches the verified account identity. Do not accept a request based only on an unverified email or a forwarded message.
4. Move the request to `in_review`. Use a short, user-safe note; notes in `resolution_note` are visible to the requester.
5. If the request is rejected, provide a user-safe reason and leave the request in `rejected`. Do not include internal security details.

## 2. Business ownership and tenant scope

1. Read `scope.business_ids` and `scope.sole_owner_business_ids`; do not rely only on the legacy single `business_id` column.
2. For every business in `sole_owner_business_ids`, arrange and verify an ownership transfer to an active, authorized successor.
3. Confirm the successor can access the business and its required records before removing the requester’s membership.
4. Do not remove the only active owner/admin or strand a tenant without an accountable owner.
5. Preserve organization-owned invoices, payment records, tax records, employment records and audit trails where retention is required or permitted.

## 3. Legal holds and retention

1. Inspect the applicable `organization_legal_holds` records and retention policies before changing or deleting any data.
2. Record which categories must be retained, the legal basis, the retention period and the review/expiry date.
3. A legal hold overrides ordinary deletion scheduling. Do not delete held data.
4. If the legal basis, controller identity, jurisdiction or retention period is unclear, pause the request and obtain qualified legal review.

## 4. Personal-data inventory

Before processing, create a request-specific inventory of personal data associated with the authenticated user. At minimum, inspect:

- Supabase Auth identity and authentication metadata.
- Profile and staff-directory fields, including names, emails, phone numbers and avatars.
- User preferences, notifications, sessions, OAuth connections and credentials.
- Personal files and storage objects, including profile images and attachments.
- Consent records and marketing preferences.
- Application records that contain personal data but are not organization-owned business records.
- Logs and audit trails that identify the user; determine whether deletion, pseudonymization or lawful retention applies.

Do not assume that deleting `auth.users` alone removes all personal data. Do not run broad deletes against tenant, finance, HR, audit or payment tables.

## 5. Processing and verification

1. Use an approved, reviewed deletion/anonymization procedure for each inventoried category. The current application does not automate this purge.
2. Where a user is a staff member, transfer required ownership first, then remove or anonymize the personal staff record according to the approved retention decision.
3. Verify downstream processors and storage locations have been handled where required.
4. Verify the account is no longer able to authenticate and that personal profile/staff data has been removed or pseudonymized as approved.
5. Verify retained organization-owned records remain intact and legal holds are respected.
6. Send a completion notice through a verified channel. The general support intake for users who cannot access their email is still not verified.

## 6. Evidence and status

The current operator RPC intentionally supports only `in_review` and `rejected`. It does not mark a request `completed`, and it does not delete data.

Until an independently reviewed processing/evidence mechanism is implemented:

- Keep the request in `in_review` after review.
- Store processing evidence in the approved internal case/change record, not in user-visible `resolution_note`.
- Do not use direct SQL to set `status = 'completed'` as a substitute for the missing completion control.
- Do not tell the requester that deletion is complete until the processing steps and evidence have been independently checked.

## 7. Launch blockers

The following remain open and must be closed before claiming full data-deletion readiness:

- Automated or formally controlled personal-data deletion/pseudonymization.
- Verified downstream processor deletion and backup lifecycle.
- A tested completion-notification channel.
- A secure completion-evidence workflow with independent validation.
- Verified assisted-deletion support for users who cannot access their account email.
- Legal review of controller identity, jurisdictions, lawful bases and retention schedules.

**Safety boundary:** this runbook is a controlled interim procedure. It is not legal advice and does not establish that Avenize is fully compliant with every applicable data-protection law.
