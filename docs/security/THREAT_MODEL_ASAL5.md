# Avenize ASAL-5 Threat Model

## Assets
Business records, customer/contact data, finance, HR, documents, receipts, meetings, recordings, transcripts, exports, AI context, credentials, payment state, entitlements, audit records and organization structure.

## Trust boundaries
Internet -> Cloudflare DNS/WAF/edge (when proxied) -> current legacy Avenize Worker until approved cutover, or the selected Vercel hosting origin after cutover -> browser/application -> Supabase Auth/Data API/Edge Functions -> PostgreSQL/RLS -> private storage and third-party providers.

Third-party content (documents, email, transcripts, web results) is untrusted data.

## Primary attacker paths
- credential stuffing and account takeover
- stolen/replayed sessions
- IDOR and cross-tenant access
- privilege escalation
- unsafe SECURITY DEFINER/RPC use
- malicious uploads
- signed-URL abuse
- forged/replayed payment webhooks
- business-logic manipulation
- AI prompt injection and unauthorized tool use
- dependency/supply-chain compromise
- CI/CD credential theft
- destructive actions and excessive exports

## Highest-risk Avenize surfaces
1. PostgreSQL SECURITY DEFINER functions.
2. Organization/business/subsidiary membership.
3. Financial and payment state.
4. Private storage.
5. Sarah execution tools.
6. Native meeting recordings/transcripts.
7. Deployment pipeline.

## Mandatory abuse cases
- change business_id to another tenant
- use an old JWT after membership revocation
- invoke an owner-only RPC as staff
- submit a different payment amount/plan
- replay a webhook
- instruct Sarah to ignore application policy
- use a malicious document to exfiltrate data
- access a private file by guessing its object path
- expose a production secret through client code or logs
