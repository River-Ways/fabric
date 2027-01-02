-- Lease field prevents concurrent platform-pager workers from dispatching
-- duplicate pages. A stale lease can be reclaimed after a worker crash.
ALTER TABLE public.platform_incidents
  ADD COLUMN IF NOT EXISTS paging_started_at timestamptz;

CREATE INDEX IF NOT EXISTS platform_incidents_pending_page_idx
  ON public.platform_incidents (severity, opened_at)
  WHERE paged_at IS NULL;
