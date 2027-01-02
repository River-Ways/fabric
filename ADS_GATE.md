# Avenize Ads Gate

Paid advertising remains paused unless all six criteria are **PASS on the deployed production release**. Any **FAIL** or **NOT TESTED** result means **CLOSED**.

## Acceptance criteria

1. **Lead capture:** a test lead sent from a phone appears in the Ops Console with its source; a failed submission shows an error and preserves the entered data.
2. **Security:** staff can read their own data; one business cannot read another business's data; authentication is denied when the rate-limit check fails or is unavailable.
3. **Nothing dead:** every exposed function and button works or is hidden; no unexpected 404s.
4. **Customer journey:** signup, invite, contact, deal and invoice pass twice with independent fresh test accounts.
5. **Small issues:** no open silent errors, duplicate submissions or broken loading states on the customer journey.
6. **Visibility:** an alert is received when signup, lead capture or payment fails.

## Run

```sh
node scripts/ads-gate.mjs
```

Exit codes:
- `0`: OPEN — all six criteria PASS.
- `1`: CLOSED — at least one criterion FAIL.
- `2`: CLOSED — no FAIL, but at least one criterion is NOT TESTED.

The runner never converts missing evidence, unavailable dependencies or an uninterpretable response into PASS.

## Environment

Use only dedicated test accounts and a Supabase publishable/anon key. Never use customer accounts or a service-role key.

```sh
GATE_SUPABASE_URL=https://<project>.supabase.co
GATE_SUPABASE_ANON_KEY=<publishable-or-anon-key>
GATE_A_EMAIL=<dedicated-test-business-a-email>
GATE_A_PASSWORD=<dedicated-test-business-a-password>
GATE_B_EMAIL=<dedicated-test-business-b-email>
GATE_B_PASSWORD=<dedicated-test-business-b-password>
GATE_TEST_ACCOUNTS=yes
GATE_RELEASE=<full-or-short-deployed-commit-sha>
```

The two test accounts must belong to distinct test businesses. Both test businesses must each have at least one known fixture row in every table tested by the isolation probe: contacts, deals, invoices, products, transactions and staff. The probe tests both directions. Do not add production customer records to satisfy a test.

The live security probe performs test-account sign-ins and reads known fixture rows. It does not write rate-limit records or create/modify business records. Rate-limit enforcement runs through the trusted server-side Edge Function, not browser access to service-role-only RPCs.

At least one active `platform_oncall_contacts` record must be configured with a valid email and/or international phone number matching its `channel` (`email`, `sms` or `both`). A warning incident is recorded on the first qualifying failure; repeated failures reach the critical threshold and trigger the on-call pager. Email delivery is audited through `email_events`; SMS delivery is audited through `platform_pages`.

The alert path requires `PLATFORM_HEALTH_CRON_SECRET` for the scheduled health check/pager and `TERMII_API_KEY` plus `TERMII_SENDER_ID` when an on-call contact requests SMS. The pager queues email through the canonical `email-service`; that function requires `RESEND_API_KEY` and `EMAIL_FROM`. `APP_URL` is optional. Supabase manages `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` inside Edge Functions; never copy the service-role key into CI or browser configuration.

## Run from GitHub (including mobile)

After the workflow is merged, open **Actions → Production Ads Gate → Run workflow**. Enter the exact commit SHA deployed to production. The workflow checks out that release's source and loads the current `ads-gate-evidence.json` plus `evidence/` from `main`, then uploads the report as a short-lived artifact.

Configure these repository environment secrets under the `production` environment:
- `GATE_SUPABASE_URL`
- `GATE_SUPABASE_ANON_KEY` (publishable/anon key only)
- `GATE_A_EMAIL`, `GATE_A_PASSWORD`
- `GATE_B_EMAIL`, `GATE_B_PASSWORD`

The workflow never accepts a service-role key. Use GitHub's mobile Actions interface to run it; a laptop is not required.

## Manual evidence

The runner prints the exact manual evidence IDs it requires. Record one result for each ID in `ads-gate-evidence.json`:

```json
{
  "lead-phone": {
    "result": "pass",
    "by": "reviewer",
    "date": "2027-01-02T10:00:00Z",
    "release": "<deployed-commit-sha>",
    "file": "evidence/lead-phone.png"
  }
}
```

Requirements:
- `result` must be `pass` or `fail`.
- `by` must identify the reviewer.
- `date` must be a valid ISO timestamp less than 24 hours old and not in the future.
- `release` must exactly match `GATE_RELEASE`.
- `file` must point to a non-empty evidence file inside the repository's `evidence/` directory.
- A recorded FAIL is never overridden by another result.
- Evidence must be reviewed by a person. The runner verifies metadata and file location/existence; it does not claim to understand the screenshot or prove that the screenshot depicts the asserted event.

## Safety and interpretation

- The gate is read-only against production business data apart from signing in with the two dedicated test accounts.
- Never provide a service-role key, database password, or customer credentials.
- A successful HTTP status is not proof that a business operation works. Runtime function contracts, customer journeys, alerts and visible controls require witnessed evidence.
- Static source checks are supporting evidence only. They do not certify production behaviour.
- A source-code PASS does not establish that the same commit is deployed. Confirm the production deployment's commit SHA independently before setting `GATE_RELEASE`.
- Do not resume paid ads until the six production criteria are independently reviewed and all PASS.
