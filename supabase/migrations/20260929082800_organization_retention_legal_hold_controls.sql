-- Privacy / retention control plane closeout.
-- Additive to the canonical account_deletion_requests workflow.
CREATE TABLE IF NOT EXISTS public.organization_data_retention_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL UNIQUE REFERENCES public.organizations(id) ON DELETE CASCADE,
  retention_days integer NOT NULL DEFAULT 3650 CHECK (retention_days BETWEEN 30 AND 36500),
  deletion_grace_days integer NOT NULL DEFAULT 30 CHECK (deletion_grace_days BETWEEN 0 AND 3650),
  export_window_days integer NOT NULL DEFAULT 30 CHECK (export_window_days BETWEEN 1 AND 3650),
  processing_enabled boolean NOT NULL DEFAULT false,
  policy_version integer NOT NULL DEFAULT 1 CHECK (policy_version > 0),
  notes text,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.organization_legal_holds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  scope_type text NOT NULL CHECK (scope_type IN ('organization','business','user','data_domain')),
  scope_id uuid,
  data_domain text,
  reason text NOT NULL CHECK (length(trim(reason)) >= 3),
  placed_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  placed_at timestamptz NOT NULL DEFAULT now(),
  released_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  released_at timestamptz,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','released')),
  CHECK ((scope_type IN ('organization','business','user') AND scope_id IS NOT NULL) OR (scope_type='data_domain' AND data_domain IS NOT NULL)),
  CHECK ((status='active' AND released_at IS NULL) OR (status='released' AND released_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS organization_legal_holds_org_idx ON public.organization_legal_holds(organization_id,status);
CREATE INDEX IF NOT EXISTS organization_legal_holds_scope_idx ON public.organization_legal_holds(scope_type,scope_id,status);

CREATE TABLE IF NOT EXISTS public.privacy_processing_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  initiated_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  started_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  status text NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','running','completed','failed','cancelled')),
  candidates_count integer NOT NULL DEFAULT 0 CHECK (candidates_count >= 0),
  processed_count integer NOT NULL DEFAULT 0 CHECK (processed_count >= 0),
  deferred_count integer NOT NULL DEFAULT 0 CHECK (deferred_count >= 0),
  notes text
);
CREATE INDEX IF NOT EXISTS privacy_processing_runs_org_idx ON public.privacy_processing_runs(organization_id,started_at DESC);

ALTER TABLE public.organization_data_retention_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_data_retention_policies FORCE ROW LEVEL SECURITY;
ALTER TABLE public.organization_legal_holds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_legal_holds FORCE ROW LEVEL SECURITY;
ALTER TABLE public.privacy_processing_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.privacy_processing_runs FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS organization_retention_policy_admin ON public.organization_data_retention_policies;
CREATE POLICY organization_retention_policy_admin ON public.organization_data_retention_policies FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_data_retention_policies.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')))
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_data_retention_policies.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')));

DROP POLICY IF EXISTS organization_legal_holds_admin ON public.organization_legal_holds;
CREATE POLICY organization_legal_holds_admin ON public.organization_legal_holds FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_legal_holds.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')));

DROP POLICY IF EXISTS privacy_processing_runs_admin ON public.privacy_processing_runs;
CREATE POLICY privacy_processing_runs_admin ON public.privacy_processing_runs FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=privacy_processing_runs.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')));

CREATE OR REPLACE FUNCTION public.upsert_organization_retention_policy(p_organization_id uuid,p_retention_days integer,p_deletion_grace_days integer DEFAULT 30,p_export_window_days integer DEFAULT 30,p_processing_enabled boolean DEFAULT false,p_notes text DEFAULT NULL)
RETURNS public.organization_data_retention_policies LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $$
DECLARE v_row public.organization_data_retention_policies;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')) THEN RAISE EXCEPTION 'Not authorized for organization retention policy'; END IF;
 INSERT INTO public.organization_data_retention_policies(organization_id,retention_days,deletion_grace_days,export_window_days,processing_enabled,policy_version,notes,updated_by)
 VALUES(p_organization_id,p_retention_days,p_deletion_grace_days,p_export_window_days,p_processing_enabled,1,p_notes,(select auth.uid()))
 ON CONFLICT (organization_id) DO UPDATE SET retention_days=excluded.retention_days,deletion_grace_days=excluded.deletion_grace_days,export_window_days=excluded.export_window_days,processing_enabled=excluded.processing_enabled,policy_version=organization_data_retention_policies.policy_version+1,notes=excluded.notes,updated_by=(select auth.uid()),updated_at=now()
 RETURNING * INTO v_row; RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.create_organization_legal_hold(p_organization_id uuid,p_scope_type text,p_scope_id uuid DEFAULT NULL,p_data_domain text DEFAULT NULL,p_reason text DEFAULT NULL)
RETURNS public.organization_legal_holds LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $$
DECLARE v_row public.organization_legal_holds;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')) THEN RAISE EXCEPTION 'Not authorized to place legal hold'; END IF;
 INSERT INTO public.organization_legal_holds(organization_id,scope_type,scope_id,data_domain,reason,placed_by)
 VALUES(p_organization_id,p_scope_type,p_scope_id,p_data_domain,coalesce(p_reason,''),(select auth.uid())) RETURNING * INTO v_row; RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.release_organization_legal_hold(p_hold_id uuid)
RETURNS public.organization_legal_holds LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $$
DECLARE v_row public.organization_legal_holds;
BEGIN
 UPDATE public.organization_legal_holds h SET status='released',released_at=now(),released_by=(select auth.uid())
 WHERE h.id=p_hold_id AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=h.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin'))
 RETURNING h.* INTO v_row;
 IF NOT FOUND THEN RAISE EXCEPTION 'Legal hold not found or not authorized'; END IF; RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.account_deletion_retention_check(p_request_id uuid)
RETURNS TABLE(eligible boolean,blocked_by_legal_hold boolean,grace_period_elapsed boolean,retention_policy_enabled boolean,explanation text)
LANGUAGE sql SECURITY INVOKER SET search_path TO public,pg_temp AS $$
WITH req AS (
 -- `r.*` already carries business_id, so the staff-resolved one needs its own
 -- name; selecting both unaliased made every later `r.business_id` reference
 -- ambiguous and the function never compiled.
 SELECT r.*, COALESCE(s.business_id, r.business_id) AS effective_business_id, b.organization_id
 FROM public.account_deletion_requests r
 LEFT JOIN LATERAL (SELECT s.business_id FROM public.staff s WHERE s.user_id=r.user_id ORDER BY s.active DESC, s.created_at DESC LIMIT 1) s ON true
 LEFT JOIN public.businesses b ON b.id=COALESCE(s.business_id, r.business_id)
 WHERE r.id=p_request_id
), policy AS (
 SELECT p.* FROM public.organization_data_retention_policies p JOIN req r ON r.organization_id=p.organization_id
), hold AS (
 SELECT h.id FROM public.organization_legal_holds h JOIN req r ON r.organization_id=h.organization_id
 WHERE h.status='active' AND (h.scope_type='organization' OR (h.scope_type='user' AND h.scope_id=r.user_id) OR (h.scope_type='business' AND h.scope_id=r.business_id) OR (h.scope_type='data_domain' AND h.data_domain IN ('account','identity'))) LIMIT 1
)
SELECT (hold.id IS NULL AND policy.processing_enabled AND (req.requested_at + make_interval(days=>policy.deletion_grace_days)) <= now()),
       hold.id IS NOT NULL,
       (req.requested_at + make_interval(days=>COALESCE(policy.deletion_grace_days,30))) <= now(),
       COALESCE(policy.processing_enabled,false),
       CASE WHEN hold.id IS NOT NULL THEN 'Processing is blocked by an active legal hold.'
            WHEN policy.organization_id IS NULL THEN 'No organization retention policy is configured.'
            WHEN NOT policy.processing_enabled THEN 'Retention processing is disabled for this organization.'
            WHEN (req.requested_at + make_interval(days=>policy.deletion_grace_days)) > now() THEN 'Deletion grace period has not elapsed.'
            ELSE 'No active legal hold blocks processing and the grace period has elapsed.' END
FROM req LEFT JOIN policy ON true LEFT JOIN hold ON true;
$$;

CREATE OR REPLACE FUNCTION public.start_privacy_processing_run(p_organization_id uuid,p_notes text DEFAULT NULL)
RETURNS public.privacy_processing_runs LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $$
DECLARE v_row public.privacy_processing_runs;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')) THEN RAISE EXCEPTION 'Not authorized to start privacy processing'; END IF;
 INSERT INTO public.privacy_processing_runs(organization_id,initiated_by,status,notes) VALUES(p_organization_id,(select auth.uid()),'planned',p_notes) RETURNING * INTO v_row; RETURN v_row;
END $$;

REVOKE ALL ON FUNCTION public.upsert_organization_retention_policy(uuid,integer,integer,integer,boolean,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.create_organization_legal_hold(uuid,text,uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.release_organization_legal_hold(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.account_deletion_retention_check(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.start_privacy_processing_run(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.upsert_organization_retention_policy(uuid,integer,integer,integer,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_organization_legal_hold(uuid,text,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.release_organization_legal_hold(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.account_deletion_retention_check(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_privacy_processing_run(uuid,text) TO authenticated;