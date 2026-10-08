# Avenize Codebase Closure — 2026-10-08

This wave closes code-side depth gaps only. Production deployment, GitHub Actions execution, live Supabase reconciliation, Cloudflare rollout and payment certification remain separate release gates.

## Closed

- Canonical first-class primitive vocabulary, including ownership, attachment and provenance.
- Runtime structural business-object access for objects, fields, relations and saved views.
- Canonical staff/person identity contract including avatar resolution.
- Real comment file attachments using the existing file system and private storage.
- Tenant-safe comment attachment RLS.
- Mention sanitization to same-business members.
- Governed mention notifications respecting notification preferences.
- Search autocomplete, keyboard navigation and recent-search behavior verified in source.
- CSV/JSON and server-side full data export verified in source.
- Campaign delivery wiring uses the canonical campaign-send function; stale Coming Soon copy is absent from the current Campaigns page.
- Production pages contain no DEMO_* constants.
- Added a repeatable codebase closure gate: npm run avenize:codebase-closure.

## Deliberately deferred

- GitHub Actions account spending-limit / hosted-runner execution.
- Supabase live migration and Edge Function deployment/reconciliation.
- Cloudflare production rollout and live browser certification.
- Paystack/payment lifecycle certification.
- Provider credentials and external approval gates.
- Android/iOS signing and real-device/store certification.
