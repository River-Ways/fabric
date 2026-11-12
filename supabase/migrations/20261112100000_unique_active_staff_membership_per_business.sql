-- Add an explicit partial uniqueness guard for active employee identities.
-- The base schema also enforces UNIQUE (business_id, user_id) across all rows;
-- this index documents and reinforces the authorization-relevant active predicate.
-- NULL means legacy-unset and therefore remains active unless either flag is false.

DO $preflight$
DECLARE
  v_duplicate_groups INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_duplicate_groups
  FROM (
    SELECT user_id, business_id
    FROM public.staff
    WHERE user_id IS NOT NULL
      AND COALESCE(active, TRUE) = TRUE
      AND COALESCE(is_active, TRUE) = TRUE
    GROUP BY user_id, business_id
    HAVING COUNT(*) > 1
  ) duplicates;

  IF v_duplicate_groups > 0 THEN
    RAISE EXCEPTION
      'Cannot enforce unique active staff membership: % user/business pair(s) have duplicate active rows. Resolve duplicates through the staff lifecycle workflow, then retry.',
      v_duplicate_groups
      USING ERRCODE = '23505';
  END IF;
END
$preflight$;

CREATE UNIQUE INDEX IF NOT EXISTS staff_one_active_membership_per_user_business_uidx
  ON public.staff (user_id, business_id)
  WHERE user_id IS NOT NULL
    AND COALESCE(active, TRUE) = TRUE
    AND COALESCE(is_active, TRUE) = TRUE;

COMMENT ON INDEX public.staff_one_active_membership_per_user_business_uidx IS
  'Explicit active-membership uniqueness guard; the base UNIQUE (business_id, user_id) constraint remains the stronger all-row lifecycle invariant.';
