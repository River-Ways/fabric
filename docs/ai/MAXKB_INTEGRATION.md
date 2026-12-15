# MaxKB Knowledge Adapter — Avenize

**Status:** adapter implemented on an isolated feature branch; not deployed and not wired into the user interface.

## Intent

MaxKB is an optional document-knowledge service, not a replacement for Avenize's Business Brain or Ask Avenize.

- Avenize remains the system of record for CRM, finance, HR, projects, identity, permissions, and business actions.
- `maxkb-knowledge` accepts an authenticated user's question plus an optional `business_id` selector and calls one configured, published MaxKB application using MaxKB's OpenAI-compatible chat endpoint. The selector is validated against `get_current_accessible_businesses()`; multi-business users must choose explicitly.
- The function sends only the question to MaxKB. It does not forward a business ID, CRM record, financial snapshot, employee record, Supabase JWT, or service-role key.
- It cannot invoke Avenize mutations. Any answer must be treated as untrusted document text, not an authorization decision or a source of financial truth.

## Runtime configuration

Set these Supabase Edge Function secrets only after a MaxKB instance and published knowledge application have been security-reviewed:

- `MAXKB_BASE_URL`: HTTPS origin/base path of the chosen MaxKB instance, e.g. `https://knowledge.example.com`.
- `MAXKB_APPLICATION_ID`: ID of the published MaxKB application.
- `MAXKB_API_KEY`: that application's API key. Never expose this value to the browser, source code, logs, or client-side environment variables.

The function also uses the standard Supabase Edge Function environment variables. Missing MaxKB configuration returns HTTP 503 without making an upstream request.

MaxKB endpoint contract (Community API, OpenAI-compatible format):
`POST {MAXKB_BASE_URL}/api/application/{MAXKB_APPLICATION_ID}/chat/completions`
with `Authorization: Bearer {MAXKB_API_KEY}`, JSON body, and `stream: false`. The adapter reads `choices[0].message.content`.

Official reference: https://docs.maxkb.pro/dev_manual/APIKey_chat/

## Authentication and controls implemented

- Platform JWT verification is enabled in `scripts/deploy_edge_functions.sh`.
- The function independently verifies the Supabase caller JWT and resolves the selected business through the server-owned accessible-business RPC. Organization-scope access is supported; the selected business ID is never forwarded to MaxKB.
- Only production Avenize origins are accepted when an Origin header is supplied.
- Request bodies are streamed with a 16 KB hard cap; question length is capped at 2,000 characters; answer text is capped at 12,000 characters.
- Upstream response bodies are streamed with a 1 MB hard cap; calls have a 25-second timeout; redirects are rejected so the MaxKB API key is not forwarded to a redirect destination; upstream error bodies are never returned to callers.
- A per-user daily usage cap is checked against the existing `copilot_messages` log.
- The user's question and answer are written to the existing recipient-scoped copilot history. A logging failure fails closed rather than returning an unrecorded answer.
- The adapter never performs business mutations and sends no tenant identifier or live business data to MaxKB.
- Responses include a notice to verify important policy/compliance decisions against the source document.

## Important deployment gate: MaxKB security

Do not connect production data or deploy this adapter until the selected MaxKB version has been pinned and reviewed against the current official security advisories. Public advisories have reported issues across MaxKB releases, including API-key expiration inconsistencies and tenant/authorization boundaries. Confirm the exact release, patch status, container provenance, default secrets, network exposure, backup/restore, and access controls before use.

Security advisory index: https://github.com/1Panel-dev/MaxKB/security/advisories

Use synthetic, non-sensitive documents for the first proof of concept. Do not upload real customer, financial, payroll, HR, or cross-tenant records during initial evaluation.

## No-new-spend hosting assessment (October 2026)

Do not assume a free app-hosting tier is suitable for a persistent MaxKB service.

### Candidate A — Oracle Cloud Infrastructure Always Free (best hosted POC candidate, subject to availability)

- Official Always Free compute currently documents up to 2 OCPUs and 12 GB RAM for the Ampere A1 allowance, plus up to 200 GB block-volume storage across the tenancy. This is below MaxKB's published 4-core recommendation, although RAM and storage may be sufficient for a small synthetic-data experiment.
- A1 host capacity is not guaranteed in every region. Provision only resources explicitly marked **Always Free eligible**; do not rely on the temporary trial credit. Apply account budget/usage controls and verify the estimated cost is zero before creating resources.
- This is a candidate for a low-volume, synthetic-data proof of concept only—not a production SLA or customer-data host. Confirm that the selected MaxKB release and all container images support ARM64 before attempting installation.
- Official limits: https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm

### Candidate B — Hugging Face Spaces

Not a reliable free MaxKB host. Current documentation says Docker/Gradio compute Spaces on CPU Basic require a paid plan, and default disk is not persistent. Do not use it for a stateful MaxKB database.
- References: https://huggingface.co/docs/hub/spaces-overview and https://huggingface.co/docs/hub/main/en/spaces-config-reference

### Candidate C — existing machine

If the team already controls an always-on Linux machine with Docker and enough disk/RAM, a private lab install can avoid a new hosting bill. Keep it private, use synthetic data, and do not expose the admin interface directly to the internet. This is not an option until an existing machine is confirmed.

### Candidate D — no MaxKB host at all

If no eligible server already exists and Oracle Free is unavailable or unsuitable, defer hosting MaxKB. Implement the first document-Q&A experience with Avenize's existing Supabase/Ask Avenize infrastructure and a minimal document retrieval layer, or keep this adapter disabled until a genuinely zero-cost host is available. This avoids introducing an unverified free-tier dependency into the production path.

No provider account has been created, no resources have been provisioned, and no costs have been incurred by this repository change.

## Rollout plan

1. Deploy a reviewed MaxKB release in an isolated environment with private networking, TLS, strong non-default secrets, restricted admin access, and backups.
2. Create a test knowledge base with synthetic policy, onboarding, and project-handover documents.
3. Set the three `MAXKB_*` secrets in a non-production Supabase environment.
4. Deploy only `maxkb-knowledge` with platform JWT verification enabled.
5. Verify authentication, membership denial, CORS, usage cap, timeout/error handling, retrieval quality, source attribution, and prompt-injection resistance.
6. Add a dedicated UI entry only after the adapter is proven. Keep Ask Avenize as the native live-business assistant; label the new experience as document knowledge.
7. Before production, review retention/consent for copilot history, the MaxKB API-key lifecycle, tenant isolation, and GPL-3.0 licensing implications.

## Acceptance checklist

- [ ] Unauthenticated call returns 401.
- [ ] Authenticated user without a business membership returns 403.
- [ ] Disallowed browser Origin is rejected.
- [ ] Missing configuration returns 503 and sends no outbound request.
- [ ] A valid question reaches only the configured MaxKB application.
- [ ] Upstream failure/timeout returns a generic error without leaking upstream details.
- [ ] Usage cap is enforced.
- [ ] Conversation history remains recipient-scoped under existing RLS policies.
- [ ] Prompt-injection content in a document cannot trigger Avenize actions or override Avenize authorization.
- [ ] No real business data is sent to MaxKB as part of this document-Q&A request.
- [ ] MaxKB release and licensing are approved before production rollout.

## Known limitations

- This is an isolated server-side adapter, not yet integrated into the Avenize UI.
- Source passages are returned only if the selected MaxKB application exposes them in the OpenAI-compatible response; otherwise the `sources` list is empty. Do not represent a generated answer as source-cited unless source metadata is verified.
- MaxKB deployment, secrets provisioning, runtime tests, security review, and production verification have not been performed by this change.
