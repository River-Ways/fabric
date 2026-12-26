# Ads Gate candidate evidence — 2026-12-26

## Candidate lineage

- Candidate branch: `ads-gate/final-certification-r4-20261226`
- Refund-ordering fix: `0446df9bf40fdc139b01c024ff94769fb132b549`
- Governance manifest refresh PR: [#1133](https://github.com/River-Ways/fabric/pull/1133)
- Governance manifest merge: `44de4fcdce403902741c8dd49f4cd3d0636865de`
- This evidence-note commit is intended to trigger a fresh exact-SHA validation run after the manifest merge.

## Refund-before-settlement correction

The final privileged-RPC migration redefined `settle_payment` and moved the payment-ledger transition to `success` before the subscription upsert. The refund reconciliation trigger therefore ran before the subscription existed; settlement then created an active subscription after the refund had been recorded.

The winning function was corrected so subscription creation precedes the `success` transition. The payment status trigger can now replay a recorded pre-settlement refund within the same transaction, and the function re-reads the subscription before returning its state.

On commit `0446df9`, the fresh PostgreSQL migration-chain job passed:
- Atomic payment settlement and retry
- Refund idempotency and pre-settlement reconciliation
- Durable conversion identity and claim ACL
- Cross-tenant RLS attack suite
- Privileged RPC caller-claims matrix

These are CI database results, not evidence that migrations have been applied to the production Supabase project.

## Governance artifacts

PR #1133 refreshed exactly six generated artifacts:
- `supabase/constitution/index-manifest.json`
- `supabase/constitution/policy-manifest.json`
- `supabase/constitution/rpc-manifest.json`
- `supabase/constitution/schema-manifest.json`
- `supabase/constitution/trigger-manifest.json`
- `supabase/contract/production_contract.json`

The isolated generator workflow enforced the exact six-file boundary. The PR's Brand Constitution check passed. The merge is a repository change only; it does not alter production data or database state.

## Certification state

Certification remains open. The merged candidate must be revalidated on one exact SHA. Remaining external/release evidence includes a Vercel Preview build and validation, authorized security inspection unobstructed by the production managed challenge, and the human/external review required by the release gates. No production promotion, DNS change, customer-data mutation, or payment action is authorized by this record.
