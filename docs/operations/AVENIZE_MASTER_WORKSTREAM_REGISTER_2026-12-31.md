# Avenize Master Workstream Register — 31 December 2026

**Operating rule:** implement → verify → independently validate → certify → release. An open PR, successful individual job, or READY Preview is not a production release. Do not close a workstream until its required evidence is complete.

**Last checked:** 31 December 2026, 17:20 UTC  
**Production release:** NOT AUTHORIZED / NOT PERFORMED  
**Production database, payments, customer data, DNS and domains:** untouched by this remediation batch.

## Ordered active register

| Priority | Workstream | Owner artifact | Current state | Evidence / next closure condition |
|---:|---|---|---|---|
| 1 | Release safety and deployment boundary | [PR #1243](https://github.com/River-Ways/fabric/pull/1243), [PR #1249](https://github.com/River-Ways/fabric/pull/1249) | **Preview verified; production blocked** | Vercel Preview for PR #1243 commit `e80a050f66d0cbc757e8292c72989393d231c8f0` is READY at https://fabric-fbwj5sbr0-apped2.vercel.app. Vercel Preview Supabase values target only `avenize-staging`; the deployed JS bundle was verified to contain the staging URL and staging publishable key, and to exclude both `placeholder.supabase.co` and the Production project ref. Production variables were not changed. Re-run the Preview against the final merged candidate, validate runtime/auth and Ads consent, then request explicit production-release approval. |
| 2 | Security, dependencies and public-booking exposure | [PR #1242](https://github.com/River-Ways/fabric/pull/1242) | **Implemented; CI re-running; certification blocked** | Production dependency audit previously reached zero vulnerabilities; browser-storage, public-surface, webhook-egress and RLS/migration tests previously passed on the earlier head. Current-head CI is re-running after additional fixes. Gitleaks now blocks current-tree findings and retains full-history findings separately; TruffleHog verified findings block while unverified findings are retained. Historical secret findings still require triage/rotation review. MobSF task-hijacking findings are accepted only when the manifest has empty task affinity and Gradle target SDK is ≥29; app backup is disabled. Do not certify until current-head scans and independent security review pass. |
| 3 | Brand constitution and approved identity | [PR #1243](https://github.com/River-Ways/fabric/pull/1243) | **Preview verified; CI pending** | Vercel Preview is READY. Confirm the rendered mark, typography, palette, metadata, canonical tagline and mobile/PWA assets on the final candidate. Production website branding remains unchanged until controlled release. |
| 4 | Migration and contract-generation safety | [PR #1248](https://github.com/River-Ways/fabric/pull/1248) | **Implemented; validation pending** | Contract seed generation now writes to a review-only artifact under `supabase/contract/`, not an existing migration. Schema Drift CI checks the generated contract and rejects migration-history edits. The contract inventory was reconciled for the Sarah quota and platform-error ingest migrations. Exact-head contract, fresh migration-chain and RLS tests must pass; no live database migration has been applied. |
| 5 | Governance probe and workflow security hardening | [PR #1246](https://github.com/River-Ways/fabric/pull/1246) | **Implemented; Semgrep and CI pending** | Added allowlisted HTTPS probe handling, redirect/DNS validation, fixed-input subprocess invocation, workflow-dispatch input hardening, pinned scanner actions and removed the curl-to-shell installer. Re-run Semgrep and workflow-safety checks on the final head; no live production probe was run. |
| 6 | Preview workflow isolation | [PR #1249](https://github.com/River-Ways/fabric/pull/1249) | **Implemented; CI pending** | Legacy Cloudflare Preview now skips build/deploy when its dedicated isolated Preview backend or credentials are absent; it never substitutes production credentials. Vercel Preview is the primary candidate lane. A skipped Cloudflare deployment is not a successful deployment certification. |
| 7 | Marketing landing and performance smoke | [PR #1245](https://github.com/River-Ways/fabric/pull/1245) | **Implemented; CI pending** | Added the Vite Preview command required by the performance smoke workflow and aligned the canonical landing-page smoke expectations. Confirm mobile/desktop UX and Lighthouse/performance jobs before closure. |
| 8 | Attendance timer persistence feedback | [PR #1247](https://github.com/River-Ways/fabric/pull/1247) | **Implemented; CI pending** | Browser-storage write failures now produce an informational message explaining that the timer preference is session-only. Verify unit, dead-UI, accessibility and mobile UX gates. |

## External release blockers — remain open

1. **Payment lifecycle:** a real end-to-end provider transaction and revenue-attribution verification has not been performed. No payment was initiated as part of this work.
2. **Historical secret review:** full-history scanner findings require classification, credential rotation where applicable, and a documented history-purge decision. No finding is silently allowlisted.
3. **20-point launch security review:** tenant isolation, effective production RLS/grants, auth abuse throttling, bot protection, strict server-side validation and other WARN/BLOCKED controls remain release evidence requirements.
4. **Production database convergence:** migration ledger drift remains a separate controlled workstream. No bulk replay or live migration was attempted.
5. **Independent review:** outside security review remains required after the candidate is published.

## Safety and closure rules

- Keep Vercel on the Free/Hobby tier; no paid upgrade is authorized.
- Vercel Preview may use only the isolated staging Supabase project. Never substitute Production credentials.
- Do not merge around required failing checks or suppress security findings to obtain a green badge.
- Do not apply migrations, alter customer/payment data, expose secrets, change DNS/domains, or release to Production without the required explicit approval.
- Mark each item **implemented**, **verified**, **independently validated**, **certified**, and **released** separately. A workstream is closed only when all required states and evidence are present.
