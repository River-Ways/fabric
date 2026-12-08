# AVZ-30 — Historical secret-scan triage

## Scope and result

The full-history Gitleaks run produced 48 findings across 30 historical commits:

| Rule | Findings | Reviewed classification |
|---|---:|---|
| `generic-api-key` | 34 | Public Supabase anon/config identifiers, Cloudflare Web Analytics site identifier, deterministic migration/content hashes, and fake test values |
| `aws-access-token` | 9 | AWS-shaped regex literals and known Tesseract/documentation false positives; no AWS credential value identified |
| `stripe-access-token` | 3 | Redacted or example-only Stripe placeholders in historical documentation |
| `jwt` | 1 | Public Supabase anon key in a historical workflow example, not a service-role credential |
| `curl-auth-header` | 1 | Documentation example using an environment-variable placeholder |

The report was generated with full redaction. Findings were reviewed by rule, file, commit and source context; no live credential was identified. The current branch removes credential-shaped example values from the payment-gate documentation and keeps workflow configuration references in environment variables.

The 48 exact historical fingerprints are recorded in `.gitleaksignore`. This is a narrow, commit-and-line-specific exception: new commits, new lines and new fingerprints remain subject to the full-history Gitleaks gate. No scanner-wide rule has been disabled.

## TruffleHog URI/DSN findings

TruffleHog reported 15 unverified URI/Postgres-style matches in seven test/documentation paths. The reviewed values were public test URLs, loopback-only database fixtures, or documentation placeholders; none was verified as a credential.

The current source has also been cleaned:
- The convergence test constructs its loopback database URL from separate test-only components.
- The webhook URL test builds its credentialed URL with the `URL` API rather than storing a credential-bearing URI literal.
- The payment-gate document uses local environment-variable requirements instead of example credential values.

`scripts/security/trufflehog-exclude-paths.txt` lists only those seven fixture/documentation paths. TruffleHog still scans the rest of the repository with both `verified` and `unknown` results blocking. Gitleaks continues scanning every path, including the excluded TruffleHog paths.

## Guardrails

- Do not add real credentials to examples, tests, fixtures, docs, or workflow files.
- Do not broaden either allowlist to a detector-wide or directory-wide suppression.
- Re-review exclusions if any listed path becomes production configuration or starts storing real credentials.
- Any newly detected fingerprint outside the exact Gitleaks baseline, or any TruffleHog result outside the exact fixture paths, remains release-blocking.
- No Git history rewrite or force-push was performed.
