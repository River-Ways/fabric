-- The appraisal record has no client UPDATE path.
--
-- Why this file and not 20261219090300: 998_create_all_missing_tables.sql sorts
-- after every dated migration and does
--   GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated
-- so a REVOKE in a 2026-prefixed file is undone before the chain finishes. This
-- file sorts last, which is the only place the grant stays revoked.
--
-- Verified by tests/database/47_performance_review_security.sql, which asserts
-- has_table_privilege('authenticated', 'public.performance_reviews', 'UPDATE')
-- is false AND that a direct UPDATE with the bypass flag set by hand still fails.
--
-- Writes go through: create (INSERT, policy-governed), the lifecycle RPCs, and
-- update_performance_review_draft. Deletion stays granted for drafts only; a
-- finalised review is refused by performance_review_block_finalised_delete.

REVOKE UPDATE ON public.performance_reviews FROM authenticated;
REVOKE UPDATE ON public.performance_reviews FROM anon;
