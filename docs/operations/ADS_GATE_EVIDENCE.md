# Ads Gate evidence contract

The Ads Gate reads `artifacts/ads-gate/evidence.json` by default. Override the path with `ADS_GATE_EVIDENCE_FILE`.

## Mandatory web-acquisition evidence

Every required entry must be `PASS`, match the exact checked-out 40-character commit SHA, have a valid timestamp no more than seven days old (and no more than five minutes in the future), identify a verifier, include a concise result summary, and link to at least one HTTPS source or artifact.

| Evidence key | Required proof |
|---|---|
| `cloudflare_production` | Production Worker release identity and successful live verification |
| `signup_funnel` | Real signup through authenticated application entry |
| `consent_measurement` | Browser/network evidence for reject, grant, customise, reload and withdrawal; no optional tracking before consent |
| `payment_lifecycle` | Paystack test payment through verified success and transaction record |
| `ci_execution` | Successful required GitHub Actions checks on the same SHA |
| `security_rls` | Production security configuration and tenant/RLS verification |
| `revenue_attribution` | Payment-to-ledger-to-entitlement attribution, including deduplication |

Native Android/iOS store releases are deferred from this web acquisition gate and are not silently treated as passed evidence.

## Example structure

Use the JSON Schema at `scripts/ads-gate-evidence.schema.json`. Do not copy placeholder values into a release manifest. A missing, failed, stale or cross-SHA entry remains BLOCKED. `APPROVED_NA` is not accepted for these mandatory web evidence keys.

## Verification boundary

The gate validates manifest structure, SHA binding, timestamps, verifier metadata and HTTPS links. It does **not** fetch, authenticate or independently inspect the linked artifact contents. A named independent reviewer must open each linked artifact and verify the claim before owner approval and release. The manifest is an evidence index, not a substitute for that review.

## Decision and exit codes

- `0`: GO — no source failures and every mandatory evidence entry is valid.
- `1`: source/configuration failure.
- `2`: external evidence missing, blocked, stale or invalid.

A GO from this script is necessary but does not authorise production spend or deployment.

## Consent measurement configuration

The manual Cloudflare Web Analytics loader reads `VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN`. This is a public site-measurement token, not a privileged API secret. It must be configured in the trusted production build environment; if it is absent or malformed, the beacon remains disabled. Never place Cloudflare API tokens or other privileged credentials in a `VITE_*` variable.

The production Worker CSP explicitly allows the Cloudflare beacon and Meta Pixel script origins. This source change only makes the scripts CSP-compatible; browser network captures are still required to prove consent behaviour and successful measurement.
