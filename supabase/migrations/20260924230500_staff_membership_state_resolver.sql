-- Authoritative membership-state resolver for active/deactivated staff.
CREATE OR REPLACE FUNCTION public.get_current_membership()
RETURNS TABLE(id uuid,business_id uuid,role text,is_active boolean)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
BEGIN
  RETURN QUERY
  SELECT s.id,s.business_id,s.role,COALESCE(s.is_active,s.active,true)
  FROM public.staff s
  WHERE s.user_id=auth.uid();
END;
$function$;
REVOKE ALL ON FUNCTION public.get_current_membership() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_current_membership() TO authenticated;
