# Generated contract refresh trigger

This file is a deliberate, one-shot trigger for the `Contract Manifest Refresh`
workflow on the Avenize security-audit branch. The workflow regenerates only
`supabase/contract/production_contract.json`, commits the deterministic output
to this branch, and preserves an artifact for review.

It does not apply migrations, access the production database, or change runtime
infrastructure.

Generated contract manifest was committed by the one-shot refresh workflow; this follow-up change requests a fresh read-only verification run.

The lifecycle protocol and event-bridge RPCs were added to the forward migration; regenerate the canonical contract manifest for this updated schema.

Lifecycle and regional contracts have been regenerated; this commit requests exact-head CI verification of the committed manifest and clean-install chain.

The lifecycle repair changes the generated governance and Supabase registries as well as the production contract; regenerate all committed registries before certification.

Generated governance registries and production contract are committed; this follow-up requests exact-head verification.
