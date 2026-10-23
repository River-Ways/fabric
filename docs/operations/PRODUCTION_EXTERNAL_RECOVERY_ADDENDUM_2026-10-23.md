# Avenize production recovery outside PostgreSQL — CL-21

**Status: DRAFT / OWNER VERIFICATION REQUIRED — CL-21 REMAINS OPEN.**
**Inventory timestamp:** 2026-10-23 (live, read-only connected Supabase catalog/control-plane inspection).
**Scope:** Production Supabase project kgsgqvatyleetyquffya, current Cloudflare Worker application host, Supabase Storage and Auth, Edge Functions, provider configuration, secrets, and external integrations. This is an operational preparation document, NOT an attestation that backups exist or recoveries have succeeded.

## 0. Mandatory release boundary

No production SQL or migration, account/provider setting change, secret rotation, storage transfer, payment operation, or deployment is authorized by this document. Production database convergence remains NO-GO until the precise current production-derived migration plan converges in a PostgreSQL 17 production-schema replica, its real-data hazards are assessed, backup/restore evidence is reviewed, and an owner separately approves the production change window.

The pre-apply checkbox in docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md requiring independently documented recovery of Storage objects, Auth/provider configuration, Edge Functions, project configuration and secrets is **NOT satisfied by writing this document**. Every required owner-supplied field and isolated restore drill below must be completed first. A GitHub commit is not a backup.

## 1. Evidence from the actual control planes

| Surface | Read-only evidence | Consequence |
| --- | --- | --- |
| Supabase organization plan | **Free**; verified from organization details | Do not claim managed daily database backups or PITR availability. Establish off-project user-managed dumps with restore testing. |
| Database | PostgreSQL **17.6**, eu-north-1 (Stockholm) | Use compatible PostgreSQL 17 dump/restore clients and separately validate Supabase extensions and managed schemas. |
| Storage buckets | **12** currently registered: **4 public, 8 private** | Inventory must use live names, not a hard-coded list of 10. |
| Storage object metadata | **2 rows** in storage.objects (one avatars, one meeting-captures) at inspection | Metadata count is NOT a physical-object backup nor proof of recoverability. Never use object metadata to repair actual Storage blobs via SQL. |
| Edge Functions | **39 active** function slugs | Match backed-up source and configuration to every deployed slug, version and verify_jwt setting. |
| Production application routing | wrangler.jsonc: Cloudflare Worker name avenize, asset directory ./dist, routes avenize.com and app.avenize.com | Current recovery/rollback must be Cloudflare-based. Stale Vercel deployment is authenticated containment, not the production rollback path. |
| Previous disaster-recovery doc | docs/operations/AVENIZE_DISASTER_RECOVERY.md, v1.0, 2026-08-24 | Contains unsupported PITR assumption, Vercel primary host/rollback and old Postgres 15/full-chain claims; do not use as executable release instructions. |

**Storage bucket names and public flags, case-sensitive:**

| Bucket | Public |
| --- | --- |
| announcements | yes |
| Avatar | yes |
| avatars | yes |
| brand-assets | yes |
| capture-attachments | no |
| data-exports | no |
| documents | no |
| expense-receipts | no |
| meeting-captures | no |
| meeting-recordings | no |
| receipts | no |
| signatures | no |

The previously reported bucket named **files** does not appear in the current live catalog. Do not coalesce **Avatar** and **avatars**; their IDs are distinct.

### Live-to-migration storage drift (read-only reconciliation; corrected)

The canonical migration chain declares 10 Storage buckets; production currently registers 12. Three buckets present live (`announcements`, `Avatar`, `expense-receipts`) have no declaration in the reviewed migration sources; one chain-declared bucket (`files`) is not yet present live. Thus **10 + 3 - 1 = 12**. Preserve case-sensitive IDs: `Avatar` and `avatars` are distinct. A production recovery must inventory these live-only buckets rather than assume schema-as-code alone reconstructs them.

**Correct effective forward repair:** `supabase/migrations/20261008200000_shadowed_schema_column_repair.sql` creates **both** `public.comment_attachments` (section 4) and the private `files` bucket (section 5; `INSERT INTO storage.buckets ... ON CONFLICT DO NOTHING`). The original declaring file, `20261008103000_comment_attachments_and_mention_notifications.sql`, cannot independently succeed against the recorded shadowed schema because `notify_comment_mentions()` refers to missing `notification_preferences.mentions`; the later repair first adds that column. Both objects remain absent in the current production catalog, but the reviewed plan **does include the effective forward repair**. The prior assertion in this addendum that a new reviewed-set migration was needed solely for these objects was incorrect and is withdrawn.

**Pin the branch-specific approval plan:** `main` currently lists **13** files in `supabase/contract/convergence_plan.json` (GitHub blob `a6554f30…`); `reconcile/pre-ads-final-certification` (PR #603 base) lists **30** (blob `b88afd75…`). Both include `20261008200000_shadowed_schema_column_repair.sql`, neither needs `20261008103000` for this fix. These are separate, non-interchangeable migration packages; all release reviews and rehearsal evidence must identify the exact branch, full commit SHA, plan SHA-256 manifest, and environment. Do not infer deploy safety merely from plan membership, because CL-12's remaining replica aborts are unresolved.

**Expected bucket-count transition, not a production claim:** If the effective forward repair succeeds and the existing 12 buckets remain, adding `files` makes **13 live buckets** (12 + 1). Do not create this bucket independently or run the repair outside the reviewed, tested convergence procedure.

**Actual object metadata count:** a fresh read-only query found **1** `storage.objects` record in `avatars`, **1** in `meeting-captures`, and **0** in each of the other ten live buckets (**2 total**). These are metadata only; Storage file bytes, backups, integrity hashes and isolated restore have **not** been verified. Never repair object bodies through direct SQL writes to `storage.objects`.

## 2. Actual backup entitlements and scope boundaries

**Supabase Free:** The connected organization is Free. Official Supabase documentation states that automatic daily database backups and PITR are not included for Free plans. Thus the earlier claim "Supabase manages database backups and point-in-time recovery" is an unverified, currently unsupported recovery dependency. RPO and RTO must be set from a demonstrable **independent** backup regimen, not from a non-existent managed retention window.

**Database logical archive:** A properly scoped logical export may include auth.users and related Auth database records when the auth schema and data are actually exported; inspect the archive TOC and isolated restore to establish inclusion. It does NOT copy Auth provider settings/OAuth client configuration, SMTP provider credentials, JWT signing configuration, deployed Edge Function bundles, or Storage blob contents. Supabase Storage metadata is in Postgres; blobs are in object storage. Neither metadata-only recovery nor schema-only rehearsal equals data recovery.

**Exact RPO/RTO:** PENDING OWNER DECISION. Targets must identify which components are covered, source timestamp, frequency, retention, isolation, encryption, owner, and independent restore-test evidence. Do not substitute '<1 hour' estimates from the August document.

Official references (provider docs may evolve):
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore
- https://supabase.com/docs/guides/storage/management/download-objects
- https://supabase.com/docs/guides/storage/schema/design
- https://developers.cloudflare.com/workers/versions-and-deployments/rollbacks/

## 3. Database and Auth users — record actual coverage

**Prepare, no production mutation:**
1. Owner specifies an encrypted, access-controlled **off-project** backup destination, independent retention policy and designated custodian. Never put connection strings, dumps, raw personal data, API tokens or evidence containing these into Git or chat.
2. With a **read-only** database credential and PostgreSQL 17 client, take an archive matching the approved runbook, checksum and record archive TOC. Verify the actual included schemas, in particular auth, public, storage metadata and schema migrations. A schema-only archive does not cover users or business rows.
3. Restore archive into a fully isolated, disposable PostgreSQL 17 target with **no production URLs, webhooks, credentials or outbound side effects**. Confirm representative record counts, critical keys/relationships, function signatures, RLS state, sequences and auth user-count consistency. Handle Supabase-managed schemas/extensions per official guide; do not assume generic self-hosted Postgres equals a complete Supabase project.
4. Capture the exact backup timestamp, archive digest, client/server versions, sanitized errors, isolated-restore result, coverage exceptions and approving custodian in a protected evidence ledger.

**Do not** test recovery by restoring over live production or by executing production data-changing SQL. Postgres backup restoration does not solve OAuth/provider configuration recovery (below).

## 4. Storage objects — separate from PostgreSQL

**Backup design awaiting owner confirmation:** Determine whether the organization has an independent, encrypted object-copy destination with access policies and retention. Supabase Storage files can be exported using authorized Supabase Storage CLI/API or S3-compatible tooling; credentials belong in a vault or an injected short-lived environment, not in scripts or this document.

**Owner-approved rehearsal plan:**
1. At a named checkpoint, enumerate all 12 live bucket IDs, each public flag, policies and object manifest via API and metadata queries (read-only). Capture object path identifiers only in a restricted evidence store; do not expose private filenames in public PR logs.
2. Export/copy each actual object **body** into an encrypted isolated backup destination. Validate number of objects, per-object byte length and SHA256 where supported, and cross-check against storage.objects and bucket configuration. Investigate empty buckets and any unexpected/orphan metadata.
3. Restore copies via the **Storage API** to isolated test buckets/project, not via INSERT/UPDATE/DELETE to storage.objects. Verify content hashes, MIME/size limits, private access denies, signed URL expiry, tenant separation and correct public exposure.
4. Prove that the DB restore's metadata and the restored object bodies refer to the same checkpoint. Document how to reconcile objects added/deleted between snapshots, never silently overwrite post-snapshot production data.
5. Record encryption, destination, retention, custodians, last successful copy, last successful isolated restore and exceptions.

**Current gap:** Only bucket metadata and two storage.objects metadata rows have been inspected. **No object bytes were exported or restored.** No automatic Storage backup posture has been verified.

## 5. Auth and external identity-provider configuration

**Configuration inventory required (names/settings only; NEVER secret values):**
- Supabase Authentication configuration: site URL, allowlisted redirect URLs, enabled providers, password/MFA/passkey policies, email/SMTP template and rate-limit settings, CAPTCHA, session/JWT settings.
- OAuth provider consoles: client ownership/recovery admins, redirect URLs, allowed domains, organization access, backup/recreation and recovery of client secrets.
- JWT signing and Supabase API keys: names/IDs, custodian, storage vault path/reference, rotation and emergency replacement steps; warn that key rotation may invalidate active user sessions/tokens.
- Email sender / SMTP or Resend, DNS and sender-domain settings, verification and propagation checks.

**Recovery exercise:** Recreate provider configuration in an isolated project, use **test provider identities** only, exercise signup, login, callback and logout, verify PKCE callback origin and redirected URL allowlist; compare Auth user counts if restoring data. Do not reuse live OAuth client credentials against untrusted test domains. Record discrepancies without leaking secrets.

**Current gap:** This connector exposed no verified Auth provider-configuration export or secret-custody source. DO NOT mark this section complete until an owner supplies the authoritative configuration record.

## 6. Edge Functions and secrets

**Observed:** 39 active Edge Functions. Their deployed slug/version/verify_jwt metadata is discoverable via the connected provider and must be snapshotted at the checkpoint. Git contains functions source; repository source alone cannot prove the deployed version or reproduce secret configuration.

**Required recoverable artifacts:** signed-off git commit or archive, per-function slug, deployment version/digest, verify_jwt mode, cron/invocation dependencies, external provider/webhook URLs, required environment variable **names**, and an authorized secret-vault reference.

**Rehearsal:** Deploy the exact version of each required function into isolated test project with test-only credentials and disabled external side effects. Check authentication requirement, internal calls, CORS/preflight, retries, logs, and payment/entitlement functions with test-only provider events. Verify deployment names and provenance match recorded manifest. Do not assume a successful source build means a live function is configured.

**Secrets:** Verify authoritative password manager/vault, independent break-glass administrator, dual-person approval for high-impact rotations and recovery audit. Store only secret names and vault references in the evidence. Do not export secret *values* to GitHub, files in the repository, or chat. Supabase Edge Function secret creation/rotation requires appropriately authorized owners; no secret changes are authorized here.

**Current gap:** Function deployment metadata is known; external credentials, secret vault, current secret references and restore drill are NOT verified.

## 7. Cloudflare Worker, assets, DNS and R2

The current production routing uses Cloudflare Worker **avenize** serving local build assets from **./dist**. Record the live Worker deployment ID, git SHA/build artifact digest, Wrangler configuration, Cloudflare zone/DNS records, DNSSEC settings, custom domains, TLS, certificate posture, WAF/access settings, redirects, cache rules and API tokens by vault reference (no values). Verify whether assets.avenize.com uses an R2 bucket and its separate versioning/backup posture; it is **not** a Supabase Storage bucket.

Cloudflare supports Worker version rollback through the Dashboard or Wrangler. An application-code rollback does **not** revert Supabase DB schema, Storage blobs, queues or external state. The rollback candidate must be schema-compatible and smoke-tested. Avoid Vercel for primary rollback: the previously exposed Vercel alias is deliberately locked behind Vercel Authentication All Deployments.

**Current gap:** Cloudflare dashboard settings, live version ID, R2 data backup, and recovery privileges were not available in this inspection. An approved Cloudflare owner must validate them. No DNS, routing or deployment was changed.

## 8. Payments and stateful external integrations

Capture operational recovery owner, callback/webhook URLs, Paystack and Paddle project/environment, event IDs and last reconciled checkpoint, retry/idempotency policy, outbound email queue and duplicate-delivery controls. Never bulk replay production webhooks, test with real money, or trigger subscription settlement as a DR rehearsal. Restore database **and** reconcile payment provider state before resuming mutating traffic. Some valid provider payments can occur after a backup checkpoint; naive DB rollback must not double-charge, double-entitle or lose liability records.

The verified production database remains missing the settlement function required by the current code candidate. Real payment testing is specifically forbidden until the approved database convergence, authorization and payment test plan pass.

## 9. Incident and restoration sequence (non-destructive preparation)

1. Declare incident, identify incident commander, severity and scope. Preserve evidence and restrict who may authorize service isolation.
2. Record last-good build, schema baseline and provider checkpoint. Identify whether backup data or credentials are suspected compromised. Stop any further **destructive** or duplicate-causing operations under an approved incident protocol.
3. Prepare isolated restoration of PostgreSQL 17 archive, Auth user data as included, Storage object bodies, configuration, Edge Functions and external service mappings.
4. Reconcile coherent checkpoint across metadata, objects, provider transactions and user accounts. Restore **into isolation first**.
5. Verify negative and positive security controls: tenant RLS, unauthenticated denial, audit logging, access grants, Auth signup/login, private Storage access, Edge secrets availability, webhooks, entitlement consistency and live-compatible app route/build.
6. Only after review, request separate owner authorization for any **production** rollback or restore. A reversible Cloudflare version rollback is not a DB rollback.
7. Reopen production incrementally with monitored critical journeys; retain redacted time-stamped evidence. Log residual RPO/RTO and any irrecoverable data explicitly.

## 10. Owner-attested configuration and drill register — ALL PENDING

| Item | Required attestation/evidence | Owner decision/state |
| --- | --- | --- |
| Free-plan off-project DB backup | Destination, encryption, cadence, retention, restore transcript and checksums | PENDING |
| PITR | Explicitly **not entitled on current Free plan**; choose alternative or approved upgrade, never assume available | BLOCKED |
| Storage backup for 12 live buckets | Off-site object-body copies, checkpoint, hashes, private policy validation and restore | PENDING |
| Supabase Auth/provider configuration | Secure recreation procedure, enabled providers, callbacks, recovery admin, test login drill | PENDING |
| Edge Functions (39 active) | Per-slug version + auth + secrets references, isolated deployment/test | PENDING |
| Secret management | Vault, custodians, break-glass controls, rotation and emergency access verification | PENDING |
| Cloudflare Worker + DNS + R2 | Last-good version, zone/export, R2 physical object backup, compatible rollback rehearsal | PENDING |
| External payment/email | Provider reconciliation + webhook idempotency/recovery sign-off; no real payment now | PENDING |
| RPO/RTO | Measured and approved per data/service class, including backup blind spots | PENDING |
| Owner approval | Named production release owner, independent evidence review and explicit change window | NOT REQUESTED |

**Exit criteria for CL-21:** Each listed external recovery path has a provider-grounded procedure and a named owner; backups exist off-project where required; an isolated recovery rehearsal demonstrates object **bytes** and Auth/config/Edge functionality (not just DB schema); RPO/RTO and unrecoverable gaps are explicitly accepted. The original convergence runbook's prerequisite remains unchecked until that happens.

**Sources:**
- Supabase project and org details, storage.buckets, storage.objects, Edge Functions list read-only on 2026-10-23.
- Current wrangler.jsonc and historical recovery/runbooks in the GitHub repository.
- Official provider documentation linked above.

**Change-safety declaration:** This draft documents findings and test procedure only. No production DB, Storage, Auth, secrets, Cloudflare, domain, deployment, customer, subscription, payment or provider state was modified.
