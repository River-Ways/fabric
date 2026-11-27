# Control-plane production write gate — 27 November 2026

## Critical defect corrected in this candidate

The mainline scheduled/push-triggered Avenize Control Plane invoked two production routines automatically:

- `scripts/governance/production_certification.py` provisions a temporary auth user and temporarily grants a governance role before cleanup.
- `scripts/e2e-production.sh` creates a business and writes CRM contacts, deals, tasks and events, then attempts cleanup.

The E2E cleanup also deleted the resolved `BUSINESS_ID` even when a caller supplied a persistent E2E identity. That could delete an existing business. A second live POST to `subscription-checkout` could also create a checkout if the expected 410 tombstone had drifted.

The workflow additionally attempted to hydrate secrets from Vercel even though Cloudflare is the authoritative deployment platform.

## Changes

- Scheduled/push control-plane runs are local-only and receive no production secrets.
- Live production verification is a separate manual job, limited to `workflow_dispatch` on `main`, an explicit boolean input, a repository variable `PRODUCTION_VERIFICATION_ENABLED=true`, and the `production-verification` GitHub environment.
- Service-role credentials are scoped to only the two production verification steps. Persistent E2E credentials are not passed.
- Direct execution of production certification/E2E scripts fails closed without `ALLOW_PRODUCTION_MUTATIONS=1` and a service-role cleanup credential.
- E2E rejects persistent identities, deletes a business only when this run created a disposable user, and withholds the live checkout POST. Payment verification remains a separate owner-authorized final gate.
- Removed unused workflow-global `SUPABASE_TEST_URL` and `SUPABASE_TEST_KEY` exposure from canonical CI after repository search found no consumers.
- Added a standard-library regression suite and wired it into canonical CI and the local control-plane workflow.

## Candidate identity and verification

- Repository: `akinsify00511-cpu/fabric`
- Base: `main` at `ee853666ec98fde08273db0f83dad35f6829b227`
- Base tree: `5e585da392eea10620c3b3d3c2d262a9e3d6702d`
- Branch: `fix/control-plane-production-write-approval-gate-20261127`
- GitHub Actions was not retried or invoked for production. The current scheduled main run `45999705711` failed before steps (`runner_id=0`, `steps=null`); no production code executed in that run.
- No production read/write, migration, checkout, payment, deployment, Vercel access or secret retrieval was performed by this implementation.
- Local exact-source structural assertions are recorded in the PR. Full repository tests and hosted workflow execution remain pending a functioning runner.

## Owner-controlled enablement (not performed)

Before the manual production job can run, the owner must review the job, configure required reviewers on the `production-verification` GitHub environment, and set the repository variable `PRODUCTION_VERIFICATION_ENABLED=true`. The dispatch input defaults to false. No setting was changed here.
