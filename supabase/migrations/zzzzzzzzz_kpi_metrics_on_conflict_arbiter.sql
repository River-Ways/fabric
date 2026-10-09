-- ============================================================================
-- P0 — every governed metric failed to write
-- ============================================================================
--
-- SYMPTOM
--
-- refresh_business_metrics() returned status='error' for all 20 metrics on a
-- tenant with real data, and kpi_metrics held ZERO rows. Because every metric
-- failed, current_metrics() had nothing to return, compute_business_health()
-- had no target-backed dimensions, and the Executive Cockpit's health and
-- governed-metrics cards had nothing to render. The whole intelligence layer
-- was dead, and it failed in the quiet way: refresh_business_metrics wraps
-- each metric in EXCEPTION WHEN OTHERS (a deliberate §24 choice so one broken
-- metric cannot abort the refresh), so the failure surfaced as a status
-- string, never as an error anyone would notice.
--
-- ROOT CAUSE
--
-- 086_metric_registry_and_engine.sql:94 created the dedup key as a PARTIAL
-- index:
--
--   CREATE UNIQUE INDEX idx_kpi_metrics_biz_key_period
--     ON kpi_metrics (business_id, metric_key, period_end)
--     WHERE metric_key IS NOT NULL;
--
-- A partial index can only arbitrate ON CONFLICT when the statement's
-- inference clause repeats the predicate. The engine's upsert is:
--
--   INSERT INTO kpi_metrics (...) VALUES (...)
--   ON CONFLICT (business_id, metric_key, period_end) DO UPDATE SET ...
--
-- so Postgres rejected it with 42P10:
--
--   there is no unique or exclusion constraint matching the ON CONFLICT
--   specification
--
-- The predicate was there to tolerate legacy rows with a NULL metric_key.
-- But `period_end` is also NULL on those legacy rows, and NULLs never compare
-- equal in a unique index, so the predicate excluded nothing that the index
-- would otherwise have rejected. It bought no tolerance and cost the upsert.
--
-- THE FIX
--
-- Replace the partial index with a full unique index on the same columns.
-- Verified before applying: zero duplicate (business_id, metric_key,
-- period_end) groups and zero NULL metric_key rows exist, so the full index
-- builds without a dedup pass. metric_key is also nullable-but-never-null in
-- practice, so no NULL-tolerant behaviour is lost.
--
-- The predicate is dropped rather than repeated in the ON CONFLICT clause
-- because repeating it would make the upsert brittle: any future caller that
-- forgets the predicate breaks the same way, silently, again.
--
-- NOT changed: refresh_business_metrics' per-metric EXCEPTION block. Isolating
-- one metric is correct; the defect was that the isolated failure was
-- invisible. Suite 14 asserts the metrics actually persist, so a regression
-- of this class fails loudly.
-- ============================================================================

-- Build the replacement under a temporary name first so a database that DOES
-- hold duplicates fails here, loudly, without dropping the working index.
CREATE UNIQUE INDEX IF NOT EXISTS idx_kpi_metrics_biz_key_period_full
  ON public.kpi_metrics (business_id, metric_key, period_end);

-- Only once the full index exists is the partial one redundant.
DROP INDEX IF EXISTS public.idx_kpi_metrics_biz_key_period;

-- Keep the canonical name so the contract manifest and any external reference
-- still resolve to a single index on these columns.
ALTER INDEX IF EXISTS public.idx_kpi_metrics_biz_key_period_full
  RENAME TO idx_kpi_metrics_biz_key_period;
