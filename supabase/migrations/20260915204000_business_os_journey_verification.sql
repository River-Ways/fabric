-- Persisted verification evidence for real Business OS journeys.
CREATE TABLE IF NOT EXISTS public.business_os_journey_verifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  journey_key text NOT NULL REFERENCES public.business_os_journey_contracts(journey_key) ON DELETE CASCADE,
  business_id uuid,
  run_id uuid NOT NULL DEFAULT gen_random_uuid(),
  verification_type text NOT NULL CHECK (verification_type IN ('structural','journey','security','financial','event','graph','audit','ui')),
  status text NOT NULL CHECK (status IN ('pass','fail','blocked','skipped')),
  assertion_key text NOT NULL,
  expected text,
  observed text,
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb,
  error_message text,
  verified_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.business_os_journey_verifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated can read own journey verification" ON public.business_os_journey_verifications;
CREATE POLICY "authenticated can read own journey verification" ON public.business_os_journey_verifications FOR SELECT TO authenticated USING (business_id IS NULL OR business_id IN (SELECT business_id FROM public.organization_memberships WHERE user_id=auth.uid()));
CREATE INDEX IF NOT EXISTS idx_business_os_journey_verifications_journey ON public.business_os_journey_verifications(journey_key,verified_at DESC);
CREATE INDEX IF NOT EXISTS idx_business_os_journey_verifications_run ON public.business_os_journey_verifications(run_id);
CREATE INDEX IF NOT EXISTS idx_business_os_journey_verifications_status ON public.business_os_journey_verifications(status);
GRANT SELECT ON public.business_os_journey_verifications TO authenticated;

CREATE OR REPLACE VIEW public.business_os_journey_latest_status WITH (security_invoker=true) AS
SELECT j.journey_key,j.name,j.verification_level,
  count(v.id) FILTER (WHERE v.status='pass') AS passes,
  count(v.id) FILTER (WHERE v.status='fail') AS failures,
  count(v.id) FILTER (WHERE v.status='blocked') AS blocked,
  max(v.verified_at) AS last_verified_at,
  COALESCE(bool_and(v.status='pass') FILTER (WHERE v.id IS NOT NULL),false) AS journey_verified
FROM public.business_os_journey_contracts j
LEFT JOIN LATERAL (SELECT * FROM public.business_os_journey_verifications x WHERE x.journey_key=j.journey_key ORDER BY x.verified_at DESC LIMIT 100) v ON true
GROUP BY j.journey_key,j.name,j.verification_level;
GRANT SELECT ON public.business_os_journey_latest_status TO authenticated;
