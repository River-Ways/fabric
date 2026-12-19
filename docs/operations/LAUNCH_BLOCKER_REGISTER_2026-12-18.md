# Launch Blocker Register — 18 December 2026

Living register. Update daily; never infer status from an old report.
Statuses: `PLANNED` · `IMPLEMENTED` · `TESTED` · `INDEPENDENTLY_VERIFIED` · `CERTIFIED` · `RELEASED` · `CLOSED` · `BLOCKED_EXTERNAL` · `VERIFIED_DEFECT`

## A. Track A — launch blockers

| ID | Item | Status | Evidence | Owner | Next action |
|---|---|---|---|---|---|
| A-01 | Public marketing lead capture is non-functional in production | IMPLEMENTED · TESTED | Live: `anon` had no INSERT on `public.leads`, live policy required a non-null `business_id`, `LeadCapture.tsx` submitted `null`, `leads` count = 0. Fix: `20261218120000_public_lead_intake.sql` + the form now calls `submit_public_lead`. 29 assertions pass on a full-chain postgres:15 replay; chain 471/471 clean. **Not yet live** — needs the production apply. | Engineering | Owner approval to apply the migration |
| A-02 | Marketing enquiries have no destination or owner | IMPLEMENTED · TESTED | Destination resolved server-side from `platform_lead_routing` (caller-supplied `business_id` proven ignored); unrouted enquiries readable only by `is_platform_admin()` via `platform_marketing_leads`, surfaced in the ops console as **Marketing Leads**. Verified: destination member sees the lead, other tenant sees 0, non-admin inbox 0. | Engineering | Owner sets the destination business (or leaves it unrouted) |
| A-03 | Public intake has no abuse control | IMPLEMENTED · TESTED | Purpose-specific limiter (`consume_public_form_rate_limit`): 3 per address per hour, 10 per source per hour, honeypot accepted silently and stored nowhere, closed intake fails closed. Verified: 3 stored, 4th returns `LEAD_RATE_LIMITED`. Source addresses are **pseudonymous, not anonymous** — keyed HMAC when `app.settings.ip_hash_key` is set, otherwise MD5; the digest is never written onto the lead and counter rows are purged after a day. | Engineering | Decide: set an out-of-database hash key, or drop the per-source counter |
| A-04 | Marketing consent is not auditable | IMPLEMENTED · TESTED | `marketing_consent_events` records email, business, lead, purpose, status, consent-text version, source and timestamp. Opt-in is optional and separate from the enquiry; no event is written when it is not given. Verified both paths. | Engineering | Consent copy review before the first campaign send |
| A-05 | PR #973 writes columns that do not exist live | IMPLEMENTED | The intake migration adds `utm_source/medium/campaign/term/content`, `landing_path` and `marketing_opt_in` additively (`ADD COLUMN IF NOT EXISTS`), so #973 can rebase onto the RPC without a column failure. | Engineering | Rebase #973 on the RPC |
| A-06 | Live schema is ahead of the repository | PARTIAL | `platform_admin_lead_source_breakdown(int)` adopted into the repository (`20261218130000`). `company_leads` assessed: 0 rows, tenant-scoped policies, no repository reference — **recommend retire**, not dropped (needs explicit approval). Canonicalised lead policies: `leads_public_submit_scoped`, `leads_platform_admin_select`, `platform_marketing_leads`. | Engineering | Approve retiring `company_leads` |
| A-07 | PR #968 — owner-insights route guard | PLANNED | Draft PR, 1 file, `mergeable_state=blocked` | Engineering | Review and land with the guard test |
| A-08 | PR #967 — Superpowers runtime activation | PLANNED | Draft PR, 88 files; activation unproven at runtime | Engineering | Prove fresh-session activation, then land |
| A-09 | PR #969 — brand and adaptive onboarding | PLANNED | Draft PR, 68 files, `mergeable_state=blocked` | Engineering | Review scope against Track A/B |
| A-10 | CI runner allocation | CLOSED | Runners allocating again: `runner='GitHub Actions 1000055022'`, 5 steps, 2026-12-18T23:11Z | — | Keep the zero-cost local route as backstop |
| A-11 | Customer One end-to-end journey (signup → verify → onboarding → first value) | PLANNED | No dated end-to-end evidence for the current head | Engineering | Scripted journey against a safe environment |
| A-12 | Transactional email delivery evidence | PLANNED | No current bounce/delivery evidence for the launch path | Engineering | Delivery + retry evidence on the real domain |
| A-13 | Billing and entitlement integrity | PLANNED | Ledger/entitlement path exists; no current certification run for the launch path | Engineering | Read-only certification; no payment-mode change |

## B. Track B — marketing recovery

| ID | Item | Status | Evidence | Owner | Next action |
|---|---|---|---|---|---|
| B-01 | Public marketing surface reachable | VERIFIED | `avenize.com/` 200, `avenize.com/leads` 200, `app.avenize.com/` 200, sitemap 50 URLs, no Cloudflare challenge | — | Maintain |
| B-02 | Lead capture works end to end | BLOCKED_EXTERNAL | Code + tests complete; production still runs the broken path until the migration is approved. A configurable direct-email fallback (`VITE_SALES_EMAIL`) is in place so the form is never a dead end once an address exists — it renders nothing while unset, because a fallback to an unread mailbox loses the enquiry anyway. | Owner | Approve the production apply; set `VITE_SALES_EMAIL` once the mailbox exists |
| B-03 | Campaign schedule restored | READY | Copy and sequence prepared: two first-touch emails, a short-form message, a four-touch cadence, objection handling (`docs/marketing/OUTREACH_PLAYBOOK_2026-12-18.md`). Paid traffic stays off until B-02 clears. | Marketing | Approve the copy; publish the campaign calendar |
| B-04 | Customer conversations resumed | READY | 25-minute discovery structure, five questions, per-sector demo path and a call-notes template (`docs/marketing/DEMO_AND_DISCOVERY_2026-12-18.md`). | Marketing | Book the first 10 conversations |
| B-05 | Launch content and demo material | READY | Demo script + leave-behind template complete; content calendar still owner action. | Marketing | Approve demo flow; publish calendar to 14 Jan |
| B-06 | Early-access pipeline | READY | ICP, disqualifiers, 0–2 scoring rubric, 60-minute sourcing recipe, 20-row worksheet and qualification gates (`docs/marketing/PROSPECT_PIPELINE_2026-12-18.md`, `QUALIFICATION_AND_FOLLOWUP_2026-12-18.md`). The worksheet is unfilled by decision: no invented companies. | Marketing | Fill 20 rows; 12 scored 8+; 10 contacted |

## C. Track C — deferred (never blocking)

Standards adoption beyond the 3–4 day cap, extended observability, broader accessibility, advanced
compliance, additional automation, mobile store work.

## How to use this register

1. Every row has exactly one owner.
2. A row moves to `CLOSED` only with evidence that a reader can re-run.
3. A row that cannot be closed by 31 December becomes `BLOCKED_EXTERNAL` with the dependency named.
4. Rows are never deleted; superseded rows are marked with the replacement ID.
