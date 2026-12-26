# Secret-scan triage register

Review basis: full-history Gitleaks and TruffleHog reports from the 26 December 2026 PR security run. This register contains only detector metadata, paths, commit IDs and reasons; it never stores matched values.

## Gitleaks: 62 historical candidates reviewed

All 62 findings were inspected individually using the redacted report and source context. The exact finding fingerprints are recorded in the root `.gitleaksignore`; this is a fingerprint-only exception list, not a path-wide or detector-wide suppression. A changed line, commit or new match produces a new fingerprint and remains blocking until reviewed.

| Finding family | Review conclusion |
|---|---|
| Supabase client configuration and workflow references | Public anon/publishable key by design; only the public client variable is referenced. No service-role key is included. |
| Security audit scripts and infrastructure scanner patterns | Regex literals used to detect credentials, not credential values. |
| Consent and invite fixtures | Test-only storage identifiers and synthetic invite-token fixtures. |
| Mail gateway and API-key gateway tests | Synthetic test key strings; not provider credentials. |
| Convergence-plan entries | 64-character migration content hashes, not authentication material. |
| Security finding documentation | Deliberate negative-control examples and documented vendored Tesseract byte-sequence false positives. |
| README authorization example | Explicit redacted placeholder, not a bearer token. |
| Historical environment examples | Public Supabase publishable/anon key and a short, invalid Stripe-shaped placeholder; the old Paystack secret variable was removed from the current template. Current `.env.example` documents server-only secret placement and exposes only public configuration. |
| Historical PR validation workflow | Public Supabase anon key, not a privileged credential. |

No private credential was verified by TruffleHog. This review does not certify that every credential ever used outside the repository is safe; any separately discovered real credential must still be rotated and handled through the approved incident process.

## TruffleHog: 21 unverified records across 20 unique source locations reviewed

Every unique candidate is recorded in `scripts/security/trufflehog-reviewed-findings.json` by detector, commit, file and line. The set consists of a synthetic test email, local/fake PostgreSQL URLs with placeholder credentials, deliberate URL-userinfo rejection tests, and a documentation example using a placeholder database reference and redacted password. These are not production connection strings.

The CI verifier permits only this exact reviewed set. Any verified secret, unclassified record, malformed record, or new unverified finding fails the job. Raw values are never written to the report or allowlist.

## Revalidation rule

Do not widen these exceptions to whole directories, file classes, detector IDs or commits. If a finding moves or changes, review the new fingerprint independently. If a real credential is identified, remove it from the allowlist, rotate it, and follow the approved history-remediation process.
