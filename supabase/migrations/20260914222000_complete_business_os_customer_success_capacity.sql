-- Avenize Business OS completion layer
-- Customer Success + Resource Capacity Planning.
-- Additive, tenant-scoped, idempotent. No external dependency.

CREATE TABLE IF NOT EXISTS public.customer_success_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  contact_id UUID NOT NULL REFERENCES public.contacts(id) ON DELETE CASCADE,
  owner_id UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  health_score NUMERIC(5,2) NOT NULL DEFAULT 50 CHECK (health_score >= 0 AND health_score <= 100),
  health_status TEXT NOT NULL DEFAULT 'at_risk' CHECK (health_status IN ('healthy','watch','at_risk','critical')),
  lifecycle_stage TEXT NOT NULL DEFAULT 'onboarding' CHECK (lifecycle_stage IN ('onboarding','adopted','expansion','renewal','at_risk','churned')),
  renewal_date DATE,
  nps_score INTEGER CHECK (nps_score IS NULL OR (nps_score >= -100 AND nps_score <= 100)),
  success_plan TEXT,
  goals JSONB NOT NULL DEFAULT '[]'::jsonb,
  last_touch_at TIMESTAMPTZ,
  next_touch_at TIMESTAMPTZ,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (business_id, contact_id)
);

CREATE INDEX IF NOT EXISTS idx_customer_success_accounts_business_health
  ON public.customer_success_accounts (business_id, health_status, health_score);
CREATE INDEX IF NOT EXISTS idx_customer_success_accounts_renewal
  ON public.customer_success_accounts (business_id, renewal_date);

CREATE TABLE IF NOT EXISTS public.customer_success_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  success_account_id UUID NOT NULL REFERENCES public.customer_success_accounts(id) ON DELETE CASCADE,
  action_type TEXT NOT NULL CHECK (action_type IN ('check_in','onboarding','training','escalation','renewal','expansion','save_plan','other')),
  title TEXT NOT NULL,
  owner_id UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  due_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','done','cancelled')),
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_customer_success_actions_due
  ON public.customer_success_actions (business_id, status, due_at);

CREATE TABLE IF NOT EXISTS public.resource_capacity_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE CASCADE,
  weekly_capacity_hours NUMERIC(6,2) NOT NULL DEFAULT 40 CHECK (weekly_capacity_hours >= 0 AND weekly_capacity_hours <= 168),
  availability_percent NUMERIC(5,2) NOT NULL DEFAULT 100 CHECK (availability_percent >= 0 AND availability_percent <= 100),
  skills JSONB NOT NULL DEFAULT '[]'::jsonb,
  cost_per_hour NUMERIC(14,2),
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (business_id, staff_id)
);

CREATE TABLE IF NOT EXISTS public.resource_allocations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE CASCADE,
  project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
  week_start DATE NOT NULL,
  allocated_hours NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (allocated_hours >= 0 AND allocated_hours <= 168),
  role TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_resource_allocations_week
  ON public.resource_allocations (business_id, week_start, staff_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_resource_allocations_unique
  ON public.resource_allocations (business_id, staff_id, project_id, week_start)
  WHERE project_id IS NOT NULL;

ALTER TABLE public.customer_success_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_success_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resource_capacity_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resource_allocations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS customer_success_accounts_tenant ON public.customer_success_accounts;
CREATE POLICY customer_success_accounts_tenant ON public.customer_success_accounts
  FOR ALL USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS customer_success_actions_tenant ON public.customer_success_actions;
CREATE POLICY customer_success_actions_tenant ON public.customer_success_actions
  FOR ALL USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS resource_capacity_profiles_tenant ON public.resource_capacity_profiles;
CREATE POLICY resource_capacity_profiles_tenant ON public.resource_capacity_profiles
  FOR ALL USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS resource_allocations_tenant ON public.resource_allocations;
CREATE POLICY resource_allocations_tenant ON public.resource_allocations
  FOR ALL USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_success_accounts TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_success_actions TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.resource_capacity_profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.resource_allocations TO authenticated;

COMMENT ON TABLE public.customer_success_accounts IS 'Customer Success OS: health, lifecycle, renewal, goals and ownership per customer.';
COMMENT ON TABLE public.customer_success_actions IS 'Customer Success OS: actionable customer outcomes and follow-up queue.';
COMMENT ON TABLE public.resource_capacity_profiles IS 'Resource Capacity OS: weekly capacity, availability, skills and cost per staff member.';
COMMENT ON TABLE public.resource_allocations IS 'Resource Capacity OS: planned weekly allocation by staff and project.';
