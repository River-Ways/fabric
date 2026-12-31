# Avenize Ads Gate — six production criteria

Paid advertising remains paused unless **all six criteria are PASS on the current production release**. Any FAIL or NOT TESTED result means the gate is **CLOSED**.

This is the authoritative Ads Gate contract. Do not add unrelated requirements or treat a preview deployment as production evidence.

## Acceptance criteria

1. **Lead capture**
   - A test lead submitted from a phone appears in Riverways Admin/Ops with its source.
   - A failed submission shows a visible error and the user's entered details remain available for retry.

2. **Security**
   - Staff can read their own authorised data.
   - One business cannot read another business's data.
   - Rate limiting blocks when its check fails.

3. **Nothing dead**
   - Every exposed function and visible button works or is hidden.
   - No exposed route or function returns 404.

4. **Customer journey**
   - Signup, invite, contact, deal, and invoice succeed twice using fresh dedicated test accounts.

5. **Small issues**
   - No open silent errors, double submits, or broken loading states across those journeys.

6. **Visibility**
   - A visible Riverways Admin alert arrives when signup, lead capture, or payment fails.

## Run the gate

Local command:

```bash
node scripts/ads-gate.mjs
```

- Exit code **0** means **OPEN**.
- Exit code **1** means **CLOSED**.
- The JSON report is printed and written to `ads-gate-report.json`.

For a phone-triggerable run, use GitHub Actions → **Avenize Six-Criteria Ads Gate** → Run workflow. The workflow is manual-only, read-only against production, and bound to the protected `Production` environment. It uploads the report as an artifact even when the gate is closed.

## Required environment

- `GATE_SUPABASE_URL`: production Supabase URL for project `kgsgqvatyleetyquffya`.
- `GATE_SUPABASE_ANON_KEY`: publishable/anon key only. Never use a service-role or secret key.
- `GATE_A_EMAIL`, `GATE_A_PASSWORD`: dedicated test business A.
- `GATE_B_EMAIL`, `GATE_B_PASSWORD`: dedicated test business B.
- `GATE_TEST_ACCOUNTS=yes`: explicit assertion that A/B are dedicated test accounts, never customers.
- `GATE_RELEASE`: exact 40-character Git SHA deployed to Vercel production.
- `VERCEL_TOKEN`: read-capable Vercel token in the protected Production environment. The gate checks the latest READY production deployment and requires its Git SHA to equal `GATE_RELEASE`.

Business B must have at least one contact, deal, and invoice. The production checks only sign in and read; they do not create, update, or delete business records.

## Manual evidence

Edit the tracked `ads-gate-evidence.json` register. Store supporting non-empty files under `evidence/`. Each manual entry must contain:

```json
{
  "result": "pass",
  "by": "tester",
  "date": "2026-12-31T10:00:00Z",
  "release": "40-character-production-commit-sha",
  "file": "evidence/lead-phone.png"
}
```

Evidence is valid only when the result is `pass` or `fail`, the tester and file are present, the file is non-empty and inside `evidence/`, the date is not in the future and is less than 24 hours old, and the release exactly matches `GATE_RELEASE`. Invalid, missing, stale, or wrong-release evidence is **NOT TESTED**. A fresh recorded failure is **FAIL**.

Manual evidence IDs are listed in `ads-gate-evidence.example.json`. The gate script also runs the source checks, production read checks, Edge Function OPTIONS checks, dead-UI scan, silent-catch scan, and unchecked-mutation scan.

## Safety boundaries

- Use dedicated test accounts only. Never use customer accounts for gate testing.
- No service-role key is accepted or needed.
- The production script does not write business data, create payments, change configuration, or deploy.
- A successful OPTIONS response proves the Edge Function endpoint is deployed and responds to preflight; it does not certify its business behaviour. The manual visible-button and journey evidence remains required.
- Alert evidence must show that the alert actually arrives; an accepted request or queued event alone is not proof.
- The alert surface is the platform-admin-gated Ops Console at `/platform-ops`; incident and error changes are delivered through the Supabase Realtime publication and refreshed by the evaluator.
- The failure alert thresholds are warning on the first event (signup within 5 minutes; lead capture and payment within 15 minutes), with critical escalation at five events in the relevant window.
- A preview deployment, a passing local test, or an implementation commit is not production certification.
