-- Security closure for the Business OS completion layer.
-- Cross-entity references must resolve inside the same business tenant.

CREATE OR REPLACE FUNCTION public.validate_customer_success_tenant_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.contacts c WHERE c.id = NEW.contact_id AND c.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'customer_success_accounts: contact does not belong to business';
  END IF;
  IF NEW.owner_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = NEW.owner_id AND s.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'customer_success_accounts: owner does not belong to business';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_customer_success_tenant_links ON public.customer_success_accounts;
CREATE TRIGGER trg_customer_success_tenant_links
  BEFORE INSERT OR UPDATE OF business_id, contact_id, owner_id
  ON public.customer_success_accounts
  FOR EACH ROW EXECUTE FUNCTION public.validate_customer_success_tenant_links();

CREATE OR REPLACE FUNCTION public.validate_customer_success_action_tenant_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.customer_success_accounts a WHERE a.id = NEW.success_account_id AND a.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'customer_success_actions: success account does not belong to business';
  END IF;
  IF NEW.owner_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = NEW.owner_id AND s.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'customer_success_actions: owner does not belong to business';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_customer_success_action_tenant_links ON public.customer_success_actions;
CREATE TRIGGER trg_customer_success_action_tenant_links
  BEFORE INSERT OR UPDATE OF business_id, success_account_id, owner_id
  ON public.customer_success_actions
  FOR EACH ROW EXECUTE FUNCTION public.validate_customer_success_action_tenant_links();

CREATE OR REPLACE FUNCTION public.validate_resource_allocation_tenant_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = NEW.staff_id AND s.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'resource_allocations: staff member does not belong to business';
  END IF;
  IF NEW.project_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.projects p WHERE p.id = NEW.project_id AND p.business_id = NEW.business_id) THEN
    RAISE EXCEPTION 'resource_allocations: project does not belong to business';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_resource_allocation_tenant_links ON public.resource_allocations;
CREATE TRIGGER trg_resource_allocation_tenant_links
  BEFORE INSERT OR UPDATE OF business_id, staff_id, project_id
  ON public.resource_allocations
  FOR EACH ROW EXECUTE FUNCTION public.validate_resource_allocation_tenant_links();

REVOKE EXECUTE ON FUNCTION public.validate_customer_success_tenant_links() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.validate_customer_success_action_tenant_links() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.validate_resource_allocation_tenant_links() FROM PUBLIC, anon, authenticated;

COMMENT ON FUNCTION public.validate_customer_success_tenant_links() IS 'Trigger-only tenant binding for Customer Success relationships.';
COMMENT ON FUNCTION public.validate_customer_success_action_tenant_links() IS 'Trigger-only tenant binding for Customer Success actions.';
COMMENT ON FUNCTION public.validate_resource_allocation_tenant_links() IS 'Trigger-only tenant binding for resource allocation relationships.';
