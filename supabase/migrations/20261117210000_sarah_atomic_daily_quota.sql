-- Sarah's daily quota must be consumed atomically. A count-then-insert check
-- lets parallel requests exceed the per-business limit.
CREATE TABLE IF NOT EXISTS public.sarah_daily_usage (
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  usage_date date NOT NULL,
  question_count integer NOT NULL DEFAULT 0 CHECK (question_count >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (business_id, usage_date)
);

ALTER TABLE public.sarah_daily_usage ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.sarah_daily_usage FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.consume_sarah_daily_quota(
  p_business_id uuid,
  p_limit integer DEFAULT 100
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_count integer;
BEGIN
  IF p_business_id IS NULL OR p_limit IS NULL OR p_limit < 1 OR p_limit > 1000 THEN
    RAISE EXCEPTION 'Invalid Sarah quota request' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.get_current_accessible_businesses() accessible
     WHERE accessible.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Selected business is not accessible'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.sarah_daily_usage (business_id, usage_date, question_count)
  VALUES (p_business_id, (now() AT TIME ZONE 'UTC')::date, 1)
  ON CONFLICT (business_id, usage_date)
  DO UPDATE
     SET question_count = public.sarah_daily_usage.question_count + 1,
         updated_at = now()
   WHERE public.sarah_daily_usage.question_count < p_limit
  RETURNING question_count INTO v_count;

  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.consume_sarah_daily_quota(uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.consume_sarah_daily_quota(uuid, integer) TO authenticated, service_role;
