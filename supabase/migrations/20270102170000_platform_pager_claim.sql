-- Lease field prevents concurrent platform-pager workers from dispatching
-- duplicate pages. A stale lease can be reclaimed after a worker crash.
ALTER TABLE public.platform_incidents
  ADD COLUMN IF NOT EXISTS paging_started_at timestamptz;

CREATE INDEX IF NOT EXISTS platform_incidents_pending_page_idx
  ON public.platform_incidents (severity, opened_at)
  WHERE paged_at IS NULL;

-- Pager email is queued through Avenize's canonical transactional email rail.
ALTER TABLE public.platform_pages
  ADD COLUMN IF NOT EXISTS email_event_id uuid REFERENCES public.email_events(id) ON DELETE SET NULL;

GRANT EXECUTE ON FUNCTION public.queue_email(uuid,text,text,jsonb,uuid) TO service_role;

COMMENT ON COLUMN public.platform_pages.delivery_status IS 'queued: handed to the provider service; sent: provider acknowledged delivery; failed: provider or dispatch failure';
