
## Review response (2026-12-19, after the owner's decision)

The owner approved the protocol separately and held this branch for two
corrections. Both are closed here.

**D13 — multi-business attribution.** `register_feature_interest` and
`my_feature_interest` resolved an omitted business with `order by s.created_at
limit 1`, which files interest against the business the person joined first, not
the one they are working in. Omission is now allowed only for a single-business
member; a multi-business member must state the business (22023). Proven by
`tests/database/45_feature_interest_authorization.sql` (11 assertions) and
negative-controlled: restoring the old body fails the suite at the multi-business
case.

**D14 — two `available` claims were false.** Reports and Automations carried
`status: 'available'` with routes, while `module_status.ready = false` for both in
the migrated database, so `RequireModule` refused those routes for every customer.
Found by `scripts/validate-feature-catalogue.ts`, which now checks every available
entry's route, tool, module seed, plan tier and readiness. Both entries moved to
Coming / In development; the public `/features/automations` page, its sitemap
entry, `llms.txt` line, card, JSON-LD entry and the marketing home card were
removed, because a public page describing a module nobody can open is the same
false claim in another place.

Independent validation of the remaining 29 available entries: 0 claim failures,
0 gated, 0 without a plan tier.

Full packet: `docs/operations/reviews/FEATURE_DIRECTORY_CATALOGUE_REVIEW_PACKET.md`.
