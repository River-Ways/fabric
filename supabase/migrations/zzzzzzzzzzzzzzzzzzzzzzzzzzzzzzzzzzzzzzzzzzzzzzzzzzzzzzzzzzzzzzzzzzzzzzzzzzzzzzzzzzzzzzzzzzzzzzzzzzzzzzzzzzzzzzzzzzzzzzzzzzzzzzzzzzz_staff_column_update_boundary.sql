-- Staff profile writes are deliberately narrower than staff row visibility.
-- SECURITY DEFINER lifecycle/role/persona RPCs retain server-side mutation paths.
-- Browser clients may edit profile/HR-self fields and the existing owner/admin
-- role/member-kind workflow, but cannot mutate system-managed membership state.

REVOKE UPDATE ON TABLE public.staff FROM authenticated;

GRANT UPDATE (
  full_name,
  phone,
  job_title,
  department,
  avatar_url,
  date_of_birth,
  pronouns,
  bio,
  hobbies,
  location,
  emergency_contact,
  role,
  member_kind
) ON TABLE public.staff TO authenticated;

-- Beta tester status is a platform-controlled feature cohort, not a self-service
-- profile field. Require the protected River Ways roster and AAL2 authority.
CREATE OR REPLACE FUNCTION public.set_staff_beta_tester(
  p_staff_id uuid,
  p_is_beta_tester boolean
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'River Ways platform administrator with verified MFA required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.staff
     SET is_beta_tester = p_is_beta_tester
   WHERE id = p_staff_id;

  RETURN FOUND;
END;
$function$;

REVOKE ALL ON FUNCTION public.set_staff_beta_tester(uuid, boolean)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.set_staff_beta_tester(uuid, boolean)
  TO authenticated;

COMMENT ON FUNCTION public.set_staff_beta_tester(uuid, boolean) IS
  'Platform-controlled beta cohort assignment. Requires active River Ways operator roster and AAL2; never directly writable by tenant members.';
