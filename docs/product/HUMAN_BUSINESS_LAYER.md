# Avenize Human Business Layer

**Status:** Initial domain foundation implemented; application wiring and persistence are not yet included.  
**Branch:** `feat/avenize-human-business-layer-20261206`

## Product intent

Avenize should help businesses understand performance while respecting the people and relationships behind the work. This capability extends the existing CRM relationship intelligence, business events, business health and Sarah governance; it must not create a second CRM or an ungoverned analytics store.

## Initial domain capabilities

- **Wrapped periods:** weekly, monthly, quarterly and yearly period contracts, using explicit business-local period boundaries.
- **Evidence-backed summaries:** tenant-scoped event selection, verified/unverified counts, source coverage, currency-separated minor-unit totals and explicitly shareable event IDs.
- **Relationship intelligence:** active, needs-care, at-risk, twilight, ended, do-not-contact and unknown states. Twilight is an internal workflow signal only.
- **Business streaks:** require the complete business operating calendar; non-operating days do not break a streak; missing observations are materialized as incomplete and stop current-streak claims.
- **Promise Keeper:** evidence-backed commitment states, business-timezone due dates and human review for overdue commitments. No automated apology or outbound message.
- **Avenize Moments:** a chronological projection of verified, source-backed business events; the canonical event/source record remains authoritative.
- **Recognition:** Star Client, Loyal Star, Rising Star, Comeback Star, Referral Ambassador, Star Employee, Star Supplier and Star Partner. Recognition requires attributable verified evidence and transparent criteria. External sharing requires consent.

## Non-negotiable safeguards

1. Every event is scoped to a business and has a source reference.
2. Unverified events never contribute to reported metrics or awards.
3. Currency totals remain separated and use integer minor units.
4. Period windows are half-open: start inclusive, end exclusive.
5. No customer-facing Twilight label; no use of relationship states to deny service.
6. Communication opt-outs and ended relationships take precedence.
7. Recognition is not a revenue-only leaderboard or popularity score.
8. Public/business sharing requires the person's consent.
9. Missing observations are visible; they are never interpreted as zero or success.
10. Sarah may explain and recommend; consequential actions remain governed by existing permissions and approval rules.

## Implementation sequence

1. Domain primitives and deterministic unit tests (this change).
2. Map canonical CRM, finance, tasks, projects, people, tickets and event sources into this contract without duplicating source records.
3. Add read-only application services and report/story UI for weekly, monthly, quarterly and yearly Wrapped.
4. Add relationship timeline, Promise Keeper, follow-up recommendations and Moments.
5. Add recognition review/consent workflow and streak views.
6. Add Sarah contextual explanations and approved actions.
7. Only after code contracts and read paths are verified, propose Supabase schema/RLS/RPC changes with migration rehearsal and independent review.

## Not included in this change

No Supabase migration, schema write, production configuration, deployment, merge, live transaction, generated/demo business data, or automatic external communication.
