-- Executable Business OS journey contracts.
-- These contracts describe cross-module outcomes; they do not create duplicate domain systems.
CREATE TABLE IF NOT EXISTS public.business_os_journey_contracts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  journey_key text NOT NULL UNIQUE,
  name text NOT NULL,
  description text NOT NULL,
  entry_component text NOT NULL,
  chain text NOT NULL,
  required_tables text[] NOT NULL DEFAULT '{}',
  required_functions text[] NOT NULL DEFAULT '{}',
  required_events text[] NOT NULL DEFAULT '{}',
  required_routes text[] NOT NULL DEFAULT '{}',
  required_effects text[] NOT NULL DEFAULT '{}',
  verification_level text NOT NULL DEFAULT 'journey',
  enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.business_os_journey_contracts ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated can read business os journey contracts" ON public.business_os_journey_contracts;
CREATE POLICY "authenticated can read business os journey contracts" ON public.business_os_journey_contracts FOR SELECT TO authenticated USING (true);
GRANT SELECT ON public.business_os_journey_contracts TO authenticated;

INSERT INTO public.business_os_journey_contracts
(journey_key,name,description,entry_component,chain,required_tables,required_functions,required_events,required_routes,required_effects)
VALUES
('lead-to-revenue','Lead to Revenue','A captured lead must be able to progress through demand, quote, order, invoice, payment and revenue without leaving the canonical graph.','sales.crm','Lead → Deal → Quote → Order → Delivery → Invoice → Payment → Ledger → Revenue → Customer Success',ARRAY['leads','lead_requests','quotes','sales_orders','invoices','invoice_items','payment_transactions','business_events','entity_relationships'],ARRAY['create_lead_request','create_quote','create_sales_order','transition_demand','respond_to_quote','refresh_business_metrics'],ARRAY['DealWon'],ARRAY['/app/crm','/app/quotes','/app/finance','/app/customers'],ARRAY['state_transition','canonical_event','graph_relationship','financial_posting','audit_evidence']),
('procure-to-pay','Procure to Pay','A business need must progress through requisition, approval, purchase, receipt, payable and settlement.','procurement.purchasing','Need → Requisition → Approval → Purchase Order → Receipt → Vendor Bill → Payment → Ledger',ARRAY['requisitions','purchase_requests','purchase_orders','purchase_order_items','goods_receipts','goods_receipt_lines','liabilities','payment_transactions','business_events'],ARRAY['emit_business_event'],ARRAY['PayrollDue'],ARRAY['/app/procurement','/app/approvals','/app/finance'],ARRAY['approval_enforcement','receipt_evidence','liability_created','payment_posting','audit_evidence']),
('employee-to-payroll','Employee to Payroll','Employee time and leave must flow into payroll, liability, payment and accounting evidence.','people.payroll','Employee → Time/Leave → Payroll → Liability → Payment → Ledger',ARRAY['staff','attendance_records','leave_requests','payroll_runs','payroll_records','liabilities','payment_transactions','journal_entries'],ARRAY['emit_business_event'],ARRAY['PayrollDue','EmployeeExited'],ARRAY['/app/organization','/app/leave','/app/payroll','/app/finance'],ARRAY['time_evidence','payroll_calculation','liability_created','payment_posting','audit_evidence']),
('project-to-margin','Project to Margin','Delivery work must connect resources and costs to invoicing and margin visibility.','operations.projects','Project → Work → Resource → Cost → Delivery → Invoice → Margin',ARRAY['projects','tasks','resource_allocations','transactions','invoices','entity_relationships'],ARRAY['refresh_business_metrics'],ARRAY['ProjectDelayed','TaskCompleted'],ARRAY['/app/projects','/app/capacity','/app/finance','/app/review'],ARRAY['work_completion','cost_capture','invoice_link','margin_metric','audit_evidence']),
('event-to-action','Event to Action','A canonical business event must be observable, routable through automation and produce an auditable outcome.','automation.events','Business Event → Workflow → Action → Outcome → Metric → Diagnosis → Next Best Action',ARRAY['business_events','business_event_handlers','workflows','automation_runs','entity_relationships'],ARRAY['emit_business_event'],ARRAY['DealWon','DealLost','InvoiceOverdue','TaskCompleted','ProjectDelayed','InventoryLow','CampaignConverted','EmployeeExited','CustomerInactive','ContractExpiring','PayrollDue'],ARRAY['/app/activity','/app/automations','/app/review','/app/sarah'],ARRAY['event_recorded','handler_attempted','workflow_outcome','metric_refresh','diagnosis','next_best_action']),
('quote-portal-to-order','Quote Portal to Order','A customer can securely respond to a quote and accepted demand becomes an order in the canonical system.','sales.quote','Quote → Secure Portal → Response → Acceptance → Order',ARRAY['quotes','portal_invitations','portal_sessions','portal_comments','sales_orders','business_events'],ARRAY['get_quote_by_token','respond_to_quote','create_sales_order','transition_demand'],ARRAY['DealWon'],ARRAY['/app/quotes'],ARRAY['token_authorization','quote_transition','order_created','event_recorded','audit_evidence'])
ON CONFLICT(journey_key) DO UPDATE SET name=EXCLUDED.name,description=EXCLUDED.description,entry_component=EXCLUDED.entry_component,chain=EXCLUDED.chain,required_tables=EXCLUDED.required_tables,required_functions=EXCLUDED.required_functions,required_events=EXCLUDED.required_events,required_routes=EXCLUDED.required_routes,required_effects=EXCLUDED.required_effects,updated_at=now();

CREATE OR REPLACE VIEW public.business_os_journey_contract_status WITH (security_invoker=true) AS
SELECT j.journey_key,j.name,j.verification_level,j.enabled,
  (SELECT count(*) FROM unnest(j.required_tables) x(target) WHERE to_regclass(x.target) IS NOT NULL) AS tables_present,
  cardinality(j.required_tables) AS tables_required,
  (SELECT count(*) FROM unnest(j.required_functions) x(target) WHERE EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname=x.target)) AS functions_present,
  cardinality(j.required_functions) AS functions_required,
  (SELECT count(*) FROM unnest(j.required_events) x(target) WHERE EXISTS (SELECT 1 FROM public.business_events e WHERE e.event_type=x.target)) AS events_present,
  cardinality(j.required_events) AS events_required,
  (SELECT count(*) FROM unnest(j.required_routes)) AS routes_required,
  (SELECT count(*) FROM unnest(j.required_effects)) AS effects_required,
  (SELECT count(*) FROM unnest(j.required_tables) x(target) WHERE to_regclass(x.target) IS NOT NULL) = cardinality(j.required_tables)
  AND (SELECT count(*) FROM unnest(j.required_functions) x(target) WHERE EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname=x.target)) = cardinality(j.required_functions) AS structural_contract_complete
FROM public.business_os_journey_contracts j;
GRANT SELECT ON public.business_os_journey_contract_status TO authenticated;
