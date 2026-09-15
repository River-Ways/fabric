-- Business OS executable subcomponent registry.
-- This is a semantic contract layer over canonical domain tables/RPCs; it does not create parallel ERP systems.
CREATE TABLE IF NOT EXISTS public.business_os_subcomponents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  component_id uuid NOT NULL REFERENCES public.business_os_capabilities(id) ON DELETE CASCADE,
  subcomponent_key text NOT NULL,
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  required boolean NOT NULL DEFAULT true,
  canonical_tables text[] NOT NULL DEFAULT '{}',
  canonical_functions text[] NOT NULL DEFAULT '{}',
  edge_functions text[] NOT NULL DEFAULT '{}',
  canonical_events text[] NOT NULL DEFAULT '{}',
  workflow_keys text[] NOT NULL DEFAULT '{}',
  canonical_route text,
  state_machine text,
  transaction_chain text,
  verification_level text NOT NULL DEFAULT 'journey',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(component_id, subcomponent_key)
);

ALTER TABLE public.business_os_subcomponents ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated can read business os subcomponents" ON public.business_os_subcomponents;
CREATE POLICY "authenticated can read business os subcomponents"
  ON public.business_os_subcomponents FOR SELECT TO authenticated USING (true);
GRANT SELECT ON public.business_os_subcomponents TO authenticated;

CREATE INDEX IF NOT EXISTS idx_business_os_subcomponents_component
  ON public.business_os_subcomponents(component_id);
CREATE INDEX IF NOT EXISTS idx_business_os_subcomponents_required
  ON public.business_os_subcomponents(required);

CREATE TABLE IF NOT EXISTS public.business_os_subcomponent_contracts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subcomponent_id uuid NOT NULL REFERENCES public.business_os_subcomponents(id) ON DELETE CASCADE,
  contract_key text NOT NULL,
  contract_type text NOT NULL CHECK (contract_type IN ('table','function','edge_function','event','workflow','route','state_machine','audit','intelligence','downstream_effect')),
  target text NOT NULL,
  required boolean NOT NULL DEFAULT true,
  notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(subcomponent_id, contract_key)
);

ALTER TABLE public.business_os_subcomponent_contracts ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated can read business os subcomponent contracts" ON public.business_os_subcomponent_contracts;
CREATE POLICY "authenticated can read business os subcomponent contracts"
  ON public.business_os_subcomponent_contracts FOR SELECT TO authenticated USING (true);
GRANT SELECT ON public.business_os_subcomponent_contracts TO authenticated;

CREATE INDEX IF NOT EXISTS idx_business_os_subcomponent_contracts_subcomponent
  ON public.business_os_subcomponent_contracts(subcomponent_id);
CREATE INDEX IF NOT EXISTS idx_business_os_subcomponent_contracts_type_target
  ON public.business_os_subcomponent_contracts(contract_type, target);

CREATE OR REPLACE VIEW public.business_os_subcomponent_contract_status
WITH (security_invoker = true)
AS
SELECT
  c.domain_key,
  c.component_key,
  c.name AS component_name,
  s.subcomponent_key,
  s.name AS subcomponent_name,
  s.required,
  s.verification_level,
  count(sc.id) FILTER (WHERE sc.required) AS required_contracts,
  count(sc.id) FILTER (WHERE sc.required AND (
    CASE sc.contract_type
      WHEN 'table' THEN to_regclass(sc.target) IS NOT NULL
      WHEN 'function' THEN EXISTS (
        SELECT 1 FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = sc.target
      )
      WHEN 'event' THEN EXISTS (
        SELECT 1 FROM public.business_events e
        WHERE e.event_type = sc.target
      )
      WHEN 'workflow' THEN EXISTS (
        SELECT 1 FROM public.workflows w WHERE w.key = sc.target
      )
      ELSE true
    END
  )) AS satisfied_contracts,
  bool_and(NOT sc.required OR (
    CASE sc.contract_type
      WHEN 'table' THEN to_regclass(sc.target) IS NOT NULL
      WHEN 'function' THEN EXISTS (
        SELECT 1 FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = sc.target
      )
      WHEN 'event' THEN EXISTS (
        SELECT 1 FROM public.business_events e
        WHERE e.event_type = sc.target
      )
      WHEN 'workflow' THEN EXISTS (
        SELECT 1 FROM public.workflows w WHERE w.key = sc.target
      )
      ELSE true
    END
  )) AS contract_complete
FROM public.business_os_capabilities c
JOIN public.business_os_subcomponents s ON s.component_id = c.id
LEFT JOIN public.business_os_subcomponent_contracts sc ON sc.subcomponent_id = s.id
GROUP BY c.domain_key, c.component_key, c.name, s.subcomponent_key, s.name, s.required, s.verification_level;

COMMENT ON TABLE public.business_os_subcomponents IS 'Executable semantic subcomponent registry mapped to Avenize canonical domain systems.';
COMMENT ON TABLE public.business_os_subcomponent_contracts IS 'Machine-checkable contracts for tables, functions, events, workflows and journey dependencies.';
COMMENT ON VIEW public.business_os_subcomponent_contract_status IS 'Read-only semantic contract status; existence checks are not a substitute for real journey verification.';
