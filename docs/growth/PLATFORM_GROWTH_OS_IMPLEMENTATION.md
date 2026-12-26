# Avenize Corporate Growth OS — implementation record

**Status:** Implemented in a review branch; not deployed or certified.  
**Branch:** `feat/avenize-corporate-growth-os-20261226`  
**Route:** `/platform-growth`  
**Migration:** `20261226190000_platform_growth_workspace.sql`

## Purpose and boundary

This is Avenize's internal corporate acquisition workspace. It is not the customer-facing Marketing module and is not the tenant-scoped Growth Center.

The workspace records:
- Corporate acquisition campaigns and objectives.
- Target audience and geography at a non-identifying segment level.
- Optional campaign budget envelope and planning dates.
- Campaign content assets, channel, destination and editorial review state.

It does not store customer tenant records, lead/contact lists, customer email audiences, social access tokens, payment data or customer business content.

## Authorization

- The route requires an authenticated session and MFA, but deliberately does not require a customer-tenant staff row or onboarding completion; Avenize platform operators are a separate principal class.
- The workspace calls `platform_growth_workspace_access()` to obtain a server-side access decision.
- The access function delegates to the existing `is_platform_admin()` allowlist boundary.
- Both corporate tables have RLS enabled.
- SELECT, INSERT, UPDATE and DELETE policies independently require `is_platform_admin()`.
- INSERT requires `created_by = auth.uid()`.
- A trigger prevents creator identity from being changed after insert.
- A trigger derives `updated_by` and `updated_at` on updates.
- Anonymous and PUBLIC table privileges are revoked; authenticated CRUD is only usable through the RLS policies.

The platform-admin allowlist remains managed through the existing service-role-only path. This change does not add anyone to that allowlist or grant access.

## Current product behavior

Implemented:
- Campaign create and list.
- Campaign status updates.
- Campaign objective, audience, geography, optional budget and date fields.
- Asset create and list within a selected campaign.
- Channel and asset-type classification.
- Draft / in-review / approved / archived editorial states.
- Avenize-owned HTTPS destination validation.
- Clear unauthorized and unavailable states.

Not implemented and deliberately not implied:
- Social network OAuth or token storage.
- Email sending or newsletter delivery.
- Social publishing or scheduling.
- Partner outreach or bulk messaging.
- Paid advertising spend or ad-platform connections.
- Attribution event ingestion or revenue calculations.
- Automated AI content generation.
- Referral rewards, commissions or payouts.

An asset marked approved is not published. The interface explicitly says that no content is sent or published.

## Verification and release gates

A static contract suite is added at `tests/scripts/platform-growth-contract.test.mjs`, invoked with:

```bash
npm run test:growth-workspace
```

The suite checks the intended RLS, platform-admin policies, authorship, route protection, tenant-data separation and non-publishing boundary. A second SQL test, `tests/database/43_platform_growth_workspace_rls.sql`, exercises the actual authenticated non-admin and allowlisted platform-admin role matrix against the full PostgreSQL migration chain.

Before release:
1. Run the source-contract test and TypeScript/build checks in CI.
2. Apply the migration twice to an isolated PostgreSQL 15 database and verify idempotency.
3. Run the SQL role-matrix test for unauthenticated, authenticated non-platform-admin and platform-admin access.
4. Verify that a normal business owner cannot read, insert, update or delete either table through the Supabase client or REST API.
5. Verify that an allowed platform admin can perform CRUD and cannot rewrite `created_by`.
6. Confirm the live migration ledger and production schema before any production application.
7. Confirm that the correct Avenize operator account is already authorized through the existing allowlist; do not broaden the allowlist as part of this release.

No production migration, deployment, public publishing, outbound message, paid spend or customer-data operation has been performed by this change.
