# Avenize Codebase Closure — 2026-10-08

## Scope

This closure wave intentionally excludes production deployment, Cloudflare rollout, GitHub Actions execution, live Supabase reconciliation, and payment certification. Those are separate release gates.

The objective here is to close code-side depth gaps that can be resolved without touching production infrastructure.

## Closed in this wave

### First-class system primitives
- Canonical primitive vocabulary and compositional source contracts.
- Ownership, attachment and provenance added as explicit cross-cutting primitives.
- Runtime access layer for structural business objects, fields, relations and saved views.
- Regression tests for primitive uniqueness and contract completeness.

### Person / identity
- Canonical staff identity contract with display-name, initials and avatar resolution.
- Avatar field is explicitly part of the reusable staff selector contract.

### Collaboration
- Comment attachments now compose existing file_attachments and private storage rather than creating a second document system.
- Comment attachment records are tenant-scoped with RLS.
- Mention IDs are sanitized to members of the comment's business.
- Mentions create governed in-app notifications and respect mention preferences.

### Existing capability verification
- Search already has autocomplete, keyboard navigation and recent searches.
- Data export already generates CSV/JSON and supports server-side full backup.
- Campaigns already invoke the canonical campaign-send function; stale "Coming Soon" claims are not part of the current page implementation.
- Production pages contain no DEMO_* constants according to the closure gate.

## Verification contract

Run: npm run avenize:codebase-closure

The gate checks the reusable primitive contracts, staff identity contract, collaboration attachments/mentions, search, exports, campaign delivery wiring, and production-page demo constants.

## Still intentionally outside this wave

- GitHub Actions account spending limit / hosted runner execution.
- Supabase live migration reconciliation and Edge Function deployment.
- Cloudflare production deployment and live browser certification.
- Paystack/payment lifecycle certification.
- Provider credentials and external integration approval.
- Mobile store signing and real-device release certification.

These are deployment/release gates, not reasons to leave code-side primitives unfinished.
