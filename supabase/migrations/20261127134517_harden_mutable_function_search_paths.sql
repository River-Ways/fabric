-- Pin search_path on staging-recovered invoker helpers.
-- Schema-qualify references in these functions and keep temporary objects last.
ALTER FUNCTION public.emit_business_event(uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric)
  SET search_path = public, pg_temp;

ALTER FUNCTION public.get_current_staff()
  SET search_path = public, pg_temp;
