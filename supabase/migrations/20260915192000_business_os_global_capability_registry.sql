-- Canonical global Business OS capability registry. Domain tables remain authoritative.
CREATE TABLE IF NOT EXISTS public.business_os_capabilities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), domain_key text NOT NULL, component_key text NOT NULL,
  name text NOT NULL, description text NOT NULL, required boolean NOT NULL DEFAULT true,
  canonical_route text, dependency_keys text[] NOT NULL DEFAULT '{}', transaction_chain text,
  verification_level text NOT NULL DEFAULT 'journey', created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(domain_key, component_key)
);
ALTER TABLE public.business_os_capabilities ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated can read business os capabilities" ON public.business_os_capabilities;
CREATE POLICY "authenticated can read business os capabilities" ON public.business_os_capabilities FOR SELECT TO authenticated USING (true);
GRANT SELECT ON public.business_os_capabilities TO authenticated;
INSERT INTO public.business_os_capabilities(domain_key,component_key,name,description,canonical_route,dependency_keys,transaction_chain) VALUES
('finance','accounting','Accounting & General Ledger','Chart of accounts, journals, posting and financial close.','/app/finance','{}','Lead → Deal → Quote → Order → Delivery → Invoice → Payment → Ledger → Revenue'),
('finance','ar','Accounts Receivable','Customer invoices, receivables and collections.','/app/finance','{finance.accounting,sales.customer}','Invoice → Payment → Ledger'),
('finance','ap','Accounts Payable','Vendor bills, approvals, liabilities and settlement.','/app/finance','{finance.accounting,procurement.purchasing}','Need → Requisition → Approval → Purchase Order → Receipt → Vendor Bill → Payment → Ledger'),
('finance','cash','Cash & Bank','Cash position, reconciliation and liquidity.','/app/finance','{finance.accounting,finance.ar,finance.ap}','Payment → Cash/Bank → Reconciliation → Ledger'),
('finance','budgeting','Budgeting & Cost Centres','Budgets, actuals, variance and accountability.','/app/finance','{finance.accounting}','Budget → Actual → Variance → Action'),
('finance','tax','Tax & Localization','Tax and localized financial treatment.','/app/finance','{finance.accounting,finance.ar,finance.ap}','Transaction → Tax → Ledger → Filing'),
('people','hr','Employee Lifecycle','Employee onboarding, changes and offboarding.','/app/organization','{platform.identity}','Employee → Lifecycle → Access'),
('people','time','Attendance, Leave & Time','Attendance, leave and workforce availability.','/app/leave','{people.hr}','Employee → Time/Leave → Payroll'),
('people','performance','Performance & Learning','Goals, reviews, learning and development.','/app/learning','{people.hr,people.time}','Employee → Goal → Review → Development'),
('people','payroll','Payroll','Payroll, liabilities, approvals and payment handoff.','/app/payroll','{people.hr,people.time,finance.accounting}','Employee → Time/Leave → Payroll → Liability → Payment → Ledger'),
('sales','crm','CRM & Pipeline','Leads, opportunities, pipeline and relationships.','/app/crm','{}','Lead → Deal → Quote'),
('sales','quote','Quote-to-Order','Requests, quotes, acceptance and orders.','/app/quotes','{sales.crm}','Lead → Deal → Quote → Order'),
('sales','customer','Customer Success & Retention','Customer health, service, renewals and expansion.','/app/customers','{sales.crm,sales.quote,operations.service}','Revenue → Customer Success → Renewal/Expansion'),
('operations','projects','Projects & Delivery','Projects, work, milestones and delivery.','/app/projects','{sales.quote,people.time}','Project → Work → Resource → Cost → Delivery → Invoice → Margin'),
('operations','service','Service & Support','Cases, tickets, SLA and resolution.','/app/support','{sales.customer,communications.collaboration}','Customer → Case → SLA → Resolution'),
('operations','capacity','Resource Capacity Planning','Allocation, utilization and delivery capacity.','/app/capacity','{people.time,operations.projects}','Demand → Capacity → Allocation → Delivery'),
('procurement','vendors','Vendor Management','Vendor qualification, risk and performance.','/app/vendors','{governance.risk}','Vendor → Qualification → Purchase'),
('procurement','purchasing','Procure-to-Pay','Requisition, approval, PO, receipt, bill and payment.','/app/procurement','{procurement.vendors,finance.ap,governance.approvals}','Need → Requisition → Approval → Purchase Order → Receipt → Vendor Bill → Payment → Ledger'),
('inventory','stock','Inventory & Warehousing','Products, locations, stock, reservations and transfers.','/app/inventory','{procurement.purchasing,sales.quote}','Purchase/Order → Receipt/Reservation → Stock → Fulfilment'),
('inventory','assets','Operational Assets','Asset register, maintenance and depreciation linkage.','/app/assets','{finance.accounting,operations.service}','Acquire → Assign → Maintain → Depreciate → Retire'),
('marketing','acquisition','Marketing & Demand','Campaigns, lead capture, attribution and ROI.','/app/marketing','{sales.crm}','Campaign → Lead → Deal → Revenue → ROI'),
('marketing','automation','Marketing Automation','Triggered journeys and measurable outcomes.','/app/marketing','{marketing.acquisition,automation.events,automation.workflows}','Event → Workflow → Action → Outcome → Metric'),
('contracts','lifecycle','Contracts & Signatures','Contract lifecycle, obligations, signatures and renewals.','/app/contracts','{sales.quote,governance.approvals}','Draft → Review → Approval → Signature → Obligation → Renewal'),
('knowledge','records','Documents & Knowledge','Documents, SOPs, policies and organizational memory.','/app/knowledge','{platform.identity}','Create → Govern → Retrieve → Apply'),
('governance','risk','Risk & Compliance','Risks, controls, incidents, compliance and evidence.','/app/risks','{platform.audit}','Risk → Control → Incident → Evidence → Remediation'),
('governance','approvals','Approvals & Delegation','Policy approvals, delegation and segregation of duties.','/app/approvals','{platform.identity}','Request → Approval → Decision → Audit'),
('strategy','okrs','Strategy & OKRs','Objectives, KRs, initiatives, owners and reviews.','/app/okrs','{intelligence.bi}','Objective → Initiative → Metric → Review'),
('intelligence','bi','Business Intelligence','Governed KPIs, freshness, diagnosis and forecasting.','/app/review','{finance.accounting,sales.crm,operations.projects,people.hr}','Data → Metric → Diagnosis → Action → Outcome'),
('intelligence','graph','Business Context Graph','Cross-module relationships and impact.','/app/intelligence','{sales.crm,finance.accounting,operations.projects}','Entity → Relationship → Impact'),
('automation','workflows','Universal Workflow Engine','Cross-module workflows with approvals, retries and outcomes.','/app/automations','{automation.events,governance.approvals}','Business Event → Workflow → Action → Outcome'),
('automation','events','Business Event Bus','Canonical events for state changes and reactions.','/app/activity','{}','Business Event → Handler → Outcome → Metric'),
('ai','execution','AI Decision & Execution','Grounded intent, recommendations, confirmation and outcome learning.','/app/sarah','{intelligence.bi,intelligence.graph,automation.workflows}','Intent → Context → Recommendation → Confirmation → Action → Outcome'),
('communications','collaboration','Business Communications','Chat, meetings, comments, notifications and record links.','/app/chat','{platform.identity}','Record → Conversation → Action → Audit'),
('platform','identity','Identity, Security & Access','Authentication, authorization, RBAC/RLS and tenant safety.','/app/settings','{}','Identity → Permission → Action → Audit'),
('platform','multicompany','Multi-Company & Consolidation','Companies, subsidiaries and consolidation boundaries.','/app/subsidiaries','{platform.identity,finance.accounting}','Company → Subsidiary → Transaction → Consolidation'),
('platform','integrations','Integration & API','Imports, exports, APIs, webhooks and integrations.','/app/integrations','{platform.identity,automation.events}','External Event → Validation → Business Event → Outcome'),
('platform','audit','Audit, Observability & Data Quality','Audit, system health, data quality and evidence.','/app/data-quality','{platform.identity}','Action → Audit → Health → Remediation')
ON CONFLICT(domain_key,component_key) DO UPDATE SET name=EXCLUDED.name,description=EXCLUDED.description,canonical_route=EXCLUDED.canonical_route,dependency_keys=EXCLUDED.dependency_keys,transaction_chain=EXCLUDED.transaction_chain,updated_at=now();
CREATE INDEX IF NOT EXISTS idx_business_os_capabilities_domain ON public.business_os_capabilities(domain_key);
CREATE INDEX IF NOT EXISTS idx_business_os_capabilities_required ON public.business_os_capabilities(required);
COMMENT ON TABLE public.business_os_capabilities IS 'Canonical global Business OS completeness registry; does not replace domain data tables.';
