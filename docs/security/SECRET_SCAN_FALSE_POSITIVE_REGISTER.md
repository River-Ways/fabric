# Secret Scanner False-Positive Register

This register documents narrowly scoped historical scan exceptions. It does not authorize ignoring new findings.

## Gitleaks

`.gitleaks.toml` allowlists only the exact commit and file pairs reported by the full-history scan. Each finding was reviewed in context:

- AWS-key-shaped strings in the Tesseract WASM glue and security-scanner regression documentation are byte sequences or scanner examples, not AWS credentials.
- Stripe live-mode-shaped strings in `.env.example` and security documentation are explicit placeholders / negative-control examples, not payment credentials.
- Supabase anon-key matches are public client keys; they are not service-role keys.
- Cloudflare beacon identifiers, marketing-consent storage keys, and synthetic mail-gateway/API-key test values are non-privileged fixtures.
- The phrase `duplicate/idempotent` in the historical technical-control backlog is ordinary prose, not a credential; its Gitleaks exception is constrained to the exact finding commit, file, rule and matched phrase.
- Long strings in generated release/convergence JSON are migration filenames or integrity identifiers, not credentials.

The allowlists require both the exact historical commit and exact file path. New commits and new files remain scanned.

## TruffleHog

`.trufflehog-exclude-paths.txt` excludes only the historical fixture/documentation files that produced unverified Postgres/URI detections. They contain example/test hostnames, non-routable domains, or connection strings used as parser fixtures. TruffleHog reported zero verified credentials in that scan.

These paths remain in the Gitleaks full-history scan. New secrets elsewhere in the repository remain blocking. If a real credential is found, rotate/revoke it and remove it from history through an explicitly authorized history-rewrite process; do not add a broad scanner exception.

## Revalidation

The Gitleaks and TruffleHog jobs run against full Git history. Any change to this register or either allowlist must be reviewed alongside the scanner output and exact finding metadata.
