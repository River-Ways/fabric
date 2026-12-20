-- Rollback for 20261219090200 + 20261219090300.
--
-- Scope: this restores the shape that existed after 20261219090000/090100 —
-- the 023 lifecycle columns, the flat 032 columns, and the policies those two
-- migrations established. It does NOT revert 090000 or 090100; reverting those
-- would restore the broken write path this branch exists to repair.
--
-- Deliberately NOT automatic. Run it only as an explicit, rehearsed operation:
--
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/rollbacks/20261219090200-090300_appraisal_rollback.sql
--
-- Irreversible in one respect: performance_review_corrections is dropped, so the
-- correction ledger is lost. Export it first if the data matters:
--
--   \copy (SELECT * FROM public.performance_review_corrections ORDER BY seq) TO 'corrections.csv' CSV HEADER
--
-- Finalised reviews keep their current values; only the history of how they got
-- there is removed.

BEGIN;

-- 1. Governed writers.
DROP FUNCTION IF EXISTS public.correct_performance_review(UUID, TEXT, JSONB);
DROP FUNCTION IF EXISTS public.acknowledge_performance_review(UUID, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.sign_off_performance_review(UUID);
DROP FUNCTION IF EXISTS public.submit_performance_review(UUID);
DROP FUNCTION IF EXISTS public.update_performance_review_draft(UUID, JSONB);

-- 2. Restore the client UPDATE grant this branch removed.
GRANT UPDATE ON public.performance_reviews TO authenticated;

-- 3. Guards.
DROP TRIGGER IF EXISTS performance_reviews_block_finalised_delete ON public.performance_reviews;
DROP TRIGGER IF EXISTS performance_reviews_guard_finalised ON public.performance_reviews;
DROP TRIGGER IF EXISTS performance_reviews_ack_sync ON public.performance_reviews;

DROP FUNCTION IF EXISTS public.performance_review_block_finalised_delete();
DROP FUNCTION IF EXISTS public.performance_review_guard_finalised();
DROP FUNCTION IF EXISTS public.performance_review_sync_acknowledgement();

-- 4. The correction ledger.
DROP TABLE IF EXISTS public.performance_review_corrections;

-- 5. Concurrency control.
DROP INDEX IF EXISTS public.uq_performance_reviews_subject_period;

-- 6. Columns added by this branch. The 023/032 columns are untouched.
ALTER TABLE public.performance_reviews
  DROP COLUMN IF EXISTS acknowledgement_state,
  DROP COLUMN IF EXISTS corrected_at,
  DROP COLUMN IF EXISTS corrected_by;

COMMIT;
