-- Contract terms, identity documents and benefits are sensitive employee HR data.
-- The legacy own-row FOR ALL policies let an employee rewrite their own contract,
-- benefit amount or document verification metadata directly.

ALTER TABLE public.staff_contracts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_benefits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Staff access own contracts" ON public.staff_contracts;
DROP POLICY IF EXISTS "Staff access own documents" ON public.staff_documents;
DROP POLICY IF EXISTS "Staff access own benefits" ON public.staff_benefits;

CREATE OR REPLACE FUNCTION public.can_read_staff_hr_record(p_staff_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.staff subject
    WHERE subject.id = p_staff_id
      AND (
        subject.user_id = auth.uid()
        OR EXISTS (
          SELECT 1
          FROM public.staff manager
          WHERE manager.business_id = subject.business_id
            AND manager.user_id = auth.uid()
            AND manager.role IN ('owner', 'admin', 'manager')
            AND COALESCE(manager.active, TRUE) = TRUE
            AND COALESCE(manager.is_active, TRUE) = TRUE
        )
      )
  );
$$;

REVOKE ALL ON FUNCTION public.can_read_staff_hr_record(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_staff_hr_record(UUID) TO authenticated;

CREATE POLICY staff_contracts_select_self_or_manager
  ON public.staff_contracts FOR SELECT
  USING (public.can_read_staff_hr_record(staff_id));

CREATE POLICY staff_documents_select_self_or_manager
  ON public.staff_documents FOR SELECT
  USING (public.can_read_staff_hr_record(staff_id));

CREATE POLICY staff_benefits_select_self_or_manager
  ON public.staff_benefits FOR SELECT
  USING (public.can_read_staff_hr_record(staff_id));

REVOKE INSERT, UPDATE, DELETE ON public.staff_contracts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.staff_documents FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.staff_benefits FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.staff_contracts TO authenticated;
GRANT SELECT ON public.staff_documents TO authenticated;
GRANT SELECT ON public.staff_benefits TO authenticated;
