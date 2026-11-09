# Avenize engineering instructions

Inspect AGENTS.md, current code, tests, migrations and deployment config before changing anything. Treat historical notes as context, not current truth.

## Standard
Understand outcome and invariants → trace callers/data/permissions/failure paths → write a regression test that fails before the fix → implement the smallest root-cause correction → run focused and relevant broad checks → challenge the diff and test sensitivity → report evidence and residual risk.

Avenize is a multi-tenant Business OS. Tenant isolation, least privilege, authorization and confidentiality are release-critical. Cloudflare is the deployment target; do not introduce Vercel deployment assumptions. Inspect actual Supabase/Postgres, edge-function and React/TypeScript contracts before relying on assumptions.

Preserve user changes, migration ordering, API contracts, deterministic generated artifacts and established architecture. Never weaken guards, tests or gates to obtain a pass. Do not suppress errors or replace behavior tests with implementation snapshots.

For database/security changes test allow and deny paths, anonymous/non-member/cross-tenant contexts, grants and RLS composition, fresh isolated fixtures, migration replay and negative controls as applicable. Report commands actually run and exit codes.

Local edits and non-production tests are allowed. Production writes/migrations, live payments, deployments, merges, pushes, billing changes, paid runners and destructive operations require explicit user authorization. Never expose secrets.

Completion report: exact branch/commit, changed files, tests and results, independent challenge, environment limitations, remaining blockers and owner actions. Never claim Ads Gate YES without all mandatory evidence and independent review.