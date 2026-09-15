-- Avenize Global Business OS: executable subcomponent contract registry.
-- This is a control-plane layer only: existing domain tables remain authoritative.
-- No parallel transaction system is introduced here.

CREATE TABLE IF NOT EXISTS public.business_os_subcomponents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  domain_key text NOT NULL,
  component_key text NOT NULL,
  subcomponent_key text NOT NULL,
  name text NOT NULL,
  description text NOT NULL,
  required boolean NOT NULL DEFAULT true,
  state_model text NOT NULL DEFAULT 'active',
  canonical_route text,
  transaction_role text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(domain_key, component_key, subcomponent_key)
);

CREATE TABLE IF NOT EXISTS public.business_os_subcomponent_contracts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subcomponent_id uuid NOT NULL REFERENCES public.business_os_subcomponents(id) ON DELETE CASCADE,
  canonical_table_names text[] NOT NULL DEFAULT '{}',
  canonical_view_names text[] NOT NULL DEFAULT '{}',
  canonical_function_names text[] NOT NULL DEFAULT '{}',
  edge_function_names text[] NOT NULL DEFAULT '{}',
  event_names text[] NOT NULL DEFAULT '{}',
  workflow_capabilities text[] NOT NULL DEFAULT '{}',
  ui_routes text[] NOT NULL DEFAULT '{}',
  verification_level text NOT NULL DEFAULT 'contract',
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(subcomponent_id)
);

ALTER TABLE public.business_os_subcomponents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_os_subcomponent_contracts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "authenticated can read business os subcomponents" ON public.business_os_subcomponents;
CREATE POLICY "authenticated can read business os subcomponents"
  ON public.business_os_subcomponents FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "authenticated can read business os subcomponent contracts" ON public.business_os_subcomponent_contracts;
CREATE POLICY "authenticated can read business os subcomponent contracts"
  ON public.business_os_subcomponent_contracts FOR SELECT TO authenticated USING (true);

GRANT SELECT ON public.business_os_subcomponents TO authenticated;
GRANT SELECT ON public.business_os_subcomponent_contracts TO authenticated;

INSERT INTO public.business_os_subcomponents (domain_key, component_key, subcomponent_key, name, description, transaction_role)
VALUES
('finance','accounting','chart_of_accounts','Chart of Accounts','Account structure and posting dimensions','ledger'),
('finance','accounting','journal_entries','Journal Entries','Controlled double-entry postings','ledger'),
('finance','accounting','period_close','Period Close','Close, reopen and lock accounting periods','ledger'),
('finance','ar','invoices','Customer Invoices','Invoice creation, lifecycle and delivery','invoice'),
('finance','ar','receivables','Receivables','Outstanding balances, aging and collections','receivable'),
('finance','ar','collections','Collections','Collection actions, promises and escalation','receivable'),
('finance','ap','vendor_bills','Vendor Bills','Supplier bill capture and validation','payable'),
('finance','ap','payables','Payables','Outstanding supplier obligations','payable'),
('finance','ap','payment_runs','Payment Runs','Controlled payment batching and settlement','payment'),
('finance','cash','bank_accounts','Bank Accounts','Operational cash accounts','cash'),
('finance','cash','bank_transactions','Bank Transactions','Imported and reconciled bank movements','cash'),
('finance','cash','reconciliation','Reconciliation','Cash-to-ledger reconciliation','cash'),
('finance','budgeting','budgets','Budgets','Approved budgets by period and dimension','budget'),
('finance','budgeting','cost_centres','Cost Centres','Responsibility and cost allocation dimensions','cost'),
('finance','tax','tax_rules','Tax Rules','Jurisdictional tax configuration','tax'),
('finance','tax','tax_returns','Tax Returns','Tax reporting and filing evidence','tax'),
('people','hr','employee_lifecycle','Employee Lifecycle','Joiners, movers and leavers','employee'),
('people','hr','employee_records','Employee Records','Canonical employee master data','employee'),
('people','time','attendance','Attendance','Attendance and work presence','time'),
('people','time','leave','Leave','Leave requests, balances and approvals','leave'),
('people','time','timesheets','Timesheets','Time capture against work','time'),
('people','performance','reviews','Performance Reviews','Periodic performance cycles','performance'),
('people','performance','learning','Learning','Learning plans and completion','learning'),
('people','payroll','pay_runs','Payroll Runs','Payroll calculation and approval','payroll'),
('people','payroll','payroll_liabilities','Payroll Liabilities','Statutory and employee liabilities','liability'),
('sales','crm','leads','Leads','Lead capture, qualification and ownership','lead'),
('sales','crm','deals','Deals','Opportunity pipeline and value','deal'),
('sales','crm','activities','CRM Activities','Calls, notes, meetings and follow-ups','activity'),
('sales','quote','requests','Requests','Customer demand/request capture','request'),
('sales','quote','quotes','Quotes','Quote drafting, approval and issuance','quote'),
('sales','quote','orders','Orders','Accepted commercial orders','order'),
('sales','customer','accounts','Customer Accounts','Customer master and relationship','customer'),
('sales','customer','renewals','Renewals','Renewal pipeline and retention','renewal'),
('sales','customer','expansion','Expansion','Upsell and cross-sell opportunities','expansion'),
('operations','projects','projects','Projects','Project portfolio and delivery state','project'),
('operations','projects','tasks','Tasks','Work execution and ownership','work'),
('operations','projects','milestones','Milestones','Delivery checkpoints','delivery'),
('operations','service','tickets','Service Tickets','Support requests and service work','service'),
('operations','service','sla','SLAs','Service commitments and breaches','sla'),
('operations','capacity','resources','Resources','People/resource availability','resource'),
('operations','capacity','allocations','Allocations','Resource assignment to work','resource'),
('procurement','vendors','vendors','Vendors','Supplier master and risk','vendor'),
('procurement','vendors','vendor_performance','Vendor Performance','Supplier scorecards and outcomes','vendor'),
('procurement','purchasing','requisitions','Requisitions','Internal purchase demand','requisition'),
('procurement','purchasing','rfqs','RFQs','Competitive supplier requests','rfq'),
('procurement','purchasing','purchase_orders','Purchase Orders','Approved supplier orders','purchase_order'),
('procurement','purchasing','receipts','Receipts','Goods/service receipt confirmation','receipt'),
('inventory','stock','products','Products','Product and SKU master','product'),
('inventory','stock','warehouses','Warehouses','Warehouse and location structure','warehouse'),
('inventory','stock','stock_ledger','Stock Ledger','Immutable inventory movements','stock'),
('inventory','stock','reservations','Reservations','Reserved stock for demand','stock'),
('inventory','stock','transfers','Transfers','Inter-location stock movement','stock'),
('inventory','assets','operational_assets','Operational Assets','Tracked operational equipment','asset'),
('inventory','assets','maintenance','Maintenance','Asset maintenance lifecycle','maintenance'),
('marketing','acquisition','lead_capture','Lead Capture','Inbound lead sources and forms','lead'),
('marketing','acquisition','attribution','Attribution','UTM/source-to-revenue attribution','attribution'),
('marketing','automation','campaigns','Campaigns','Campaign planning and execution','campaign'),
('marketing','automation','journeys','Marketing Journeys','Automated customer journeys','automation'),
('marketing','automation','roi','Marketing ROI','Spend, pipeline and revenue return','metric'),
('contracts','lifecycle','contracts','Contracts','Contract lifecycle and status','contract'),
('contracts','lifecycle','signatures','Signatures','Signature requests and evidence','contract'),
('contracts','lifecycle','obligations','Obligations','Contract obligations and owners','obligation'),
('contracts','lifecycle','renewals','Contract Renewals','Expiry and renewal management','renewal'),
('knowledge','records','documents','Documents','Business documents and metadata','knowledge'),
('knowledge','records','sops','SOPs','Standard operating procedures','knowledge'),
('knowledge','records','policies','Policies','Governed business policies','knowledge'),
('knowledge','records','organizational_memory','Organizational Memory','Durable business context and decisions','knowledge'),
('governance','approvals','approval_requests','Approval Requests','Consequential action approvals','approval'),
('governance','approvals','delegation','Delegation','Time-bound authority delegation','approval'),
('governance','approvals','segregation_of_duties','Segregation of Duties','Conflicting authority controls','control'),
('governance','risk','risks','Risks','Risk register and treatment','risk'),
('governance','risk','compliance','Compliance','Compliance requirements and evidence','compliance'),
('governance','risk','incidents','Incidents','Operational/security incidents','incident'),
('strategy','okrs','objectives','Objectives','Strategic objectives','strategy'),
('strategy','okrs','key_results','Key Results','Measurable strategic outcomes','metric'),
('strategy','okrs','initiatives','Initiatives','Strategic initiatives and owners','strategy'),
('strategy','okrs','reviews','Strategy Reviews','Periodic strategy review evidence','strategy'),
('intelligence','bi','metrics','Governed Metrics','Canonical KPI definitions','metric'),
('intelligence','bi','kpi_freshness','KPI Freshness','Freshness and data quality state','metric'),
('intelligence','bi','diagnoses','Diagnoses','Root-cause analysis and evidence','diagnosis'),
('intelligence','bi','forecasts','Forecasts','Forward-looking business projections','forecast'),
('intelligence','graph','relationships','Business Relationships','Cross-module entity relationships','graph'),
('intelligence','graph','outcomes','Business Outcomes','Measured action outcomes','outcome'),
('automation','workflows','workflow_definitions','Workflow Definitions','Cross-module workflow definitions','workflow'),
('automation','workflows','workflow_runs','Workflow Runs','Durable workflow execution state','workflow'),
('automation','workflows','workflow_retries','Workflow Retries','Retry and failure recovery state','workflow'),
('automation','events','business_events','Business Events','Canonical business event envelope','event'),
('automation','events','event_delivery','Event Delivery','Event fan-out and delivery state','event'),
('ai','execution','intent_capture','Intent Capture','Grounded business intent capture','ai'),
('ai','execution','recommendations','Recommendations','Evidence-backed recommendations','ai'),
('ai','execution','consequential_actions','Consequential Actions','Confirmed actions with authorization','ai'),
('ai','execution','learning_loop','Learning Loop','Outcome feedback for recommendations','ai'),
('communications','collaboration','chat','Business Chat','Business-contextual conversations','communication'),
('communications','collaboration','meetings','Meetings','Meeting capture and records','meeting'),
('communications','collaboration','comments','Comments','Record-attached collaboration','communication'),
('communications','collaboration','notifications','Notifications','User and business notifications','communication'),
('platform','identity','rbac','RBAC','Role and permission enforcement','security'),
('platform','identity','mfa','MFA','Multi-factor authentication controls','security'),
('platform','identity','sso','SSO','Enterprise identity providers','security'),
('platform','multicompany','companies','Companies','Parent company and business structure','platform'),
('platform','multicompany','subsidiaries','Subsidiaries','Subsidiary relationships and consolidation','platform'),
('platform','multicompany','consolidation','Consolidation','Cross-company reporting and controls','platform'),
('platform','integrations','connections','Connections','External integration connections','integration'),
('platform','integrations','api','API','Governed API access','integration'),
('platform','integrations','imports_exports','Imports & Exports','Controlled data movement','integration'),
('platform','audit','audit_log','Audit Log','Immutable business activity evidence','audit'),
('platform','audit','observability','Observability','Runtime health and error visibility','observability'),
('platform','audit','data_quality','Data Quality','Completeness, freshness and integrity controls','quality')
ON CONFLICT (domain_key, component_key, subcomponent_key) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  transaction_role = EXCLUDED.transaction_role,
  updated_at = now();

-- Known canonical object mappings are intentionally limited to objects already verified in the repository.
INSERT INTO public.business_os_subcomponent_contracts
  (subcomponent_id, canonical_table_names, notes)
SELECT s.id, ARRAY['avenize_bank_accounts'], 'Verified repository canonical table.'
FROM public.business_os_subcomponents s
WHERE s.domain_key='finance' AND s.component_key='cash' AND s.subcomponent_key='bank_accounts'
ON CONFLICT (subcomponent_id) DO UPDATE SET canonical_table_names=EXCLUDED.canonical_table_names, notes=EXCLUDED.notes, updated_at=now();

INSERT INTO public.business_os_subcomponent_contracts
  (subcomponent_id, canonical_table_names, notes)
SELECT s.id, ARRAY['avenize_payroll_runs'], 'Verified repository canonical table.'
FROM public.business_os_subcomponents s
WHERE s.domain_key='people' AND s.component_key='payroll' AND s.subcomponent_key='pay_runs'
ON CONFLICT (subcomponent_id) DO UPDATE SET canonical_table_names=EXCLUDED.canonical_table_names, notes=EXCLUDED.notes, updated_at=now();

INSERT INTO public.business_os_subcomponent_contracts
  (subcomponent_id, canonical_table_names, notes)
SELECT s.id, ARRAY['governance_events'], 'Verified repository canonical event table; governance event semantics remain authoritative.'
FROM public.business_os_subcomponents s
WHERE s.domain_key='governance' AND s.component_key='risk' AND s.subcomponent_key='incidents'
ON CONFLICT (subcomponent_id) DO UPDATE SET canonical_table_names=EXCLUDED.canonical_table_names, notes=EXCLUDED.notes, updated_at=now();

INSERT INTO public.business_os_subcomponent_contracts
  (subcomponent_id, canonical_table_names, notes)
SELECT s.id, ARRAY['avenize_workflow_steps'], 'Verified repository canonical workflow table; workflow definitions/runs may use adjacent canonical workflow objects.'
FROM public.business_os_subcomponents s
WHERE s.domain_key='automation' AND s.component_key='workflows' AND s.subcomponent_key='workflow_definitions'
ON CONFLICT (subcomponent_id) DO UPDATE SET canonical_table_names=EXCLUDED.canonical_table_names, notes=EXCLUDED.notes, updated_at=now();

CREATE INDEX IF NOT EXISTS idx_business_os_subcomponents_domain ON public.business_os_subcomponents(domain_key, component_key);
CREATE INDEX IF NOT EXISTS idx_business_os_contracts_subcomponent ON public.business_os_subcomponent_contracts(subcomponent_id);

CREATE OR REPLACE FUNCTION public.business_os_subcomponent_inventory()
RETURNS TABLE (
  domain_key text,
  component_key text,
  subcomponent_key text,
  name text,
  contract_state text,
  canonical_tables_found integer,
  canonical_functions_found integer,
  event_contracts integer,
  workflow_contracts integer,
  ui_contracts integer
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
  SELECT
    s.domain_key,
    s.component_key,
    s.subcomponent_key,
    s.name,
    CASE
      WHEN c.id IS NULL THEN 'unmapped'
      WHEN cardinality(c.canonical_table_names) > 0
        OR cardinality(c.canonical_function_names) > 0
        OR cardinality(c.event_names) > 0
        OR cardinality(c.workflow_capabilities) > 0
        OR cardinality(c.ui_routes) > 0 THEN 'contracted'
      ELSE 'unmapped'
    END AS contract_state,
    COALESCE((SELECT count(*)::int FROM unnest(c.canonical_table_names) n(name) WHERE to_regclass('public.' || n.name) IS NOT NULL),0),
    COALESCE((SELECT count(*)::int FROM unnest(c.canonical_function_names) n(name) WHERE EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace WHERE ns.nspname='public' AND p.proname=n.name)),0),
    COALESCE(cardinality(c.event_names),0),
    COALESCE(cardinality(c.workflow_capabilities),0),
    COALESCE(cardinality(c.ui_routes),0)
  FROM public.business_os_subcomponents s
  LEFT JOIN public.business_os_subcomponent_contracts c ON c.subcomponent_id=s.id
  WHERE s.required = true
  ORDER BY s.domain_key, s.component_key, s.name;
$$;

GRANT EXECUTE ON FUNCTION public.business_os_subcomponent_inventory() TO authenticated;
