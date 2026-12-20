-- Inactive-membership RLS closure for legacy business-membership policies.
--
-- The older feature migrations express business membership inline:
--
--   business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())
--
-- That predicate never consults staff.active/is_active, so a deactivated staff
-- row keeps reading (and, on ALL policies, writing) the business's records.
-- The canonical resolver public.get_current_staff() already fails closed on
-- both active flags and is used by the rest of the schema; this file applies
-- it to the policies that still use the inline form.
--
-- Only the two exact inline shapes are rewritten, so every policy keeps its
-- name, command and role predicate and changes ONLY the active-membership
-- check. Policies with joins or self-row predicates need individual review
-- and are deliberately not touched here.
--
-- The three billing tables are closed in
-- zzzzzzzzzzzzzzzzzzzzzzzzz_billing_read_active_membership.sql and are
-- excluded here to avoid duplicating that change.

\set ON_ERROR_STOP on

-- action_reversals: staff_access_action_reversals (ALL)
DROP POLICY IF EXISTS "staff_access_action_reversals" ON public.action_reversals;
CREATE POLICY "staff_access_action_reversals" ON public.action_reversals FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- analytics_events: Admins can view all analytics (SELECT)
DROP POLICY IF EXISTS "Admins can view all analytics" ON public.analytics_events;
CREATE POLICY "Admins can view all analytics" ON public.analytics_events FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- analytics_events: Admins can view business analytics (SELECT)
DROP POLICY IF EXISTS "Admins can view business analytics" ON public.analytics_events;
CREATE POLICY "Admins can view business analytics" ON public.analytics_events FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- analytics_summary: Admins can view summary (SELECT)
DROP POLICY IF EXISTS "Admins can view summary" ON public.analytics_summary;
CREATE POLICY "Admins can view summary" ON public.analytics_summary FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- announcements: Staff access announcements (ALL)
DROP POLICY IF EXISTS "Staff access announcements" ON public.announcements;
CREATE POLICY "Staff access announcements" ON public.announcements FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- assets: Assets are viewable by business staff (SELECT)
DROP POLICY IF EXISTS "Assets are viewable by business staff" ON public.assets;
CREATE POLICY "Assets are viewable by business staff" ON public.assets FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- assets: Staff can access assets (ALL)
DROP POLICY IF EXISTS "Staff can access assets" ON public.assets;
CREATE POLICY "Staff can access assets" ON public.assets FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- audit_logs: Admins can view audit logs (SELECT)
DROP POLICY IF EXISTS "Admins can view audit logs" ON public.audit_logs;
CREATE POLICY "Admins can view audit logs" ON public.audit_logs FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- branches: Branches are viewable by business staff (SELECT)
DROP POLICY IF EXISTS "Branches are viewable by business staff" ON public.branches;
CREATE POLICY "Branches are viewable by business staff" ON public.branches FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- branches: Staff can access their business branches (ALL)
DROP POLICY IF EXISTS "Staff can access their business branches" ON public.branches;
CREATE POLICY "Staff can access their business branches" ON public.branches FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- business_entitlements: Admins can manage business entitlements (ALL)
DROP POLICY IF EXISTS "Admins can manage business entitlements" ON public.business_entitlements;
CREATE POLICY "Admins can manage business entitlements" ON public.business_entitlements FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- business_entitlements: Business members can view entitlements (SELECT)
DROP POLICY IF EXISTS "Business members can view entitlements" ON public.business_entitlements;
CREATE POLICY "Business members can view entitlements" ON public.business_entitlements FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- business_entitlements: Staff can read own business entitlements (SELECT)
DROP POLICY IF EXISTS "Staff can read own business entitlements" ON public.business_entitlements;
CREATE POLICY "Staff can read own business entitlements" ON public.business_entitlements FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- business_object_relations: Business admins can manage object relations (ALL)
DROP POLICY IF EXISTS "Business admins can manage object relations" ON public.business_object_relations;
CREATE POLICY "Business admins can manage object relations" ON public.business_object_relations FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text])))) WITH CHECK (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- business_object_relations: Business staff can view object relations (SELECT)
DROP POLICY IF EXISTS "Business staff can view object relations" ON public.business_object_relations;
CREATE POLICY "Business staff can view object relations" ON public.business_object_relations FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- business_objects: Business admins can manage object metadata (ALL)
DROP POLICY IF EXISTS "Business admins can manage object metadata" ON public.business_objects;
CREATE POLICY "Business admins can manage object metadata" ON public.business_objects FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text])))) WITH CHECK (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- business_objects: Business staff can view object metadata (SELECT)
DROP POLICY IF EXISTS "Business staff can view object metadata" ON public.business_objects;
CREATE POLICY "Business staff can view object metadata" ON public.business_objects FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- calibration_records: Staff access calibration_records (ALL)
DROP POLICY IF EXISTS "Staff access calibration_records" ON public.calibration_records;
CREATE POLICY "Staff access calibration_records" ON public.calibration_records FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- channels: Admins can manage channels (ALL)
DROP POLICY IF EXISTS "Admins can manage channels" ON public.channels;
CREATE POLICY "Admins can manage channels" ON public.channels FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- commission_rules: Staff access commission_rules (ALL)
DROP POLICY IF EXISTS "Staff access commission_rules" ON public.commission_rules;
CREATE POLICY "Staff access commission_rules" ON public.commission_rules FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- commissions: Staff can access commissions (ALL)
DROP POLICY IF EXISTS "Staff can access commissions" ON public.commissions;
CREATE POLICY "Staff can access commissions" ON public.commissions FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- company_documents: Staff access company_documents (ALL)
DROP POLICY IF EXISTS "Staff access company_documents" ON public.company_documents;
CREATE POLICY "Staff access company_documents" ON public.company_documents FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- compliance_items: Staff access compliance_items (ALL)
DROP POLICY IF EXISTS "Staff access compliance_items" ON public.compliance_items;
CREATE POLICY "Staff access compliance_items" ON public.compliance_items FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- cost_centers: Staff can access cost centers (ALL)
DROP POLICY IF EXISTS "Staff can access cost centers" ON public.cost_centers;
CREATE POLICY "Staff can access cost centers" ON public.cost_centers FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- creditors: Staff access creditors (ALL)
DROP POLICY IF EXISTS "Staff access creditors" ON public.creditors;
CREATE POLICY "Staff access creditors" ON public.creditors FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- currency_balances: Admins can manage balances (ALL)
DROP POLICY IF EXISTS "Admins can manage balances" ON public.currency_balances;
CREATE POLICY "Admins can manage balances" ON public.currency_balances FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- currency_balances: Business staff can view balances (SELECT)
DROP POLICY IF EXISTS "Business staff can view balances" ON public.currency_balances;
CREATE POLICY "Business staff can view balances" ON public.currency_balances FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- deal_analytics: Staff access deal_analytics (ALL)
DROP POLICY IF EXISTS "Staff access deal_analytics" ON public.deal_analytics;
CREATE POLICY "Staff access deal_analytics" ON public.deal_analytics FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- debtors: Staff access debtors (ALL)
DROP POLICY IF EXISTS "Staff access debtors" ON public.debtors;
CREATE POLICY "Staff access debtors" ON public.debtors FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- decision_log: staff_access_decision_log (ALL)
DROP POLICY IF EXISTS "staff_access_decision_log" ON public.decision_log;
CREATE POLICY "staff_access_decision_log" ON public.decision_log FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- delivery_orders: Staff access delivery_orders (ALL)
DROP POLICY IF EXISTS "Staff access delivery_orders" ON public.delivery_orders;
CREATE POLICY "Staff access delivery_orders" ON public.delivery_orders FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- departments: Staff access departments (ALL)
DROP POLICY IF EXISTS "Staff access departments" ON public.departments;
CREATE POLICY "Staff access departments" ON public.departments FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- document_folders: Business staff can view folders (SELECT)
DROP POLICY IF EXISTS "Business staff can view folders" ON public.document_folders;
CREATE POLICY "Business staff can view folders" ON public.document_folders FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- documents: Business staff can manage documents (ALL)
DROP POLICY IF EXISTS "Business staff can manage documents" ON public.documents;
CREATE POLICY "Business staff can manage documents" ON public.documents FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- documents: Business staff can view documents (SELECT)
DROP POLICY IF EXISTS "Business staff can view documents" ON public.documents;
CREATE POLICY "Business staff can view documents" ON public.documents FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- equipment: Staff access equipment (ALL)
DROP POLICY IF EXISTS "Staff access equipment" ON public.equipment;
CREATE POLICY "Staff access equipment" ON public.equipment FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- events: Business members can view events (SELECT)
DROP POLICY IF EXISTS "Business members can view events" ON public.events;
CREATE POLICY "Business members can view events" ON public.events FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- functional_roles: Admins can manage own business functional roles (ALL)
DROP POLICY IF EXISTS "Admins can manage own business functional roles" ON public.functional_roles;
CREATE POLICY "Admins can manage own business functional roles" ON public.functional_roles FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- functional_roles: Users can view own business functional roles (SELECT)
DROP POLICY IF EXISTS "Users can view own business functional roles" ON public.functional_roles;
CREATE POLICY "Users can view own business functional roles" ON public.functional_roles FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- incidents: Business members can manage incidents (ALL)
DROP POLICY IF EXISTS "Business members can manage incidents" ON public.incidents;
CREATE POLICY "Business members can manage incidents" ON public.incidents FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- incidents: Business members can view incidents (SELECT)
DROP POLICY IF EXISTS "Business members can view incidents" ON public.incidents;
CREATE POLICY "Business members can view incidents" ON public.incidents FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- inventory: Business members can manage inventory (ALL)
DROP POLICY IF EXISTS "Business members can manage inventory" ON public.inventory;
CREATE POLICY "Business members can manage inventory" ON public.inventory FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text, 'manager'::text]))));

-- inventory: Business members can view inventory (SELECT)
DROP POLICY IF EXISTS "Business members can view inventory" ON public.inventory;
CREATE POLICY "Business members can view inventory" ON public.inventory FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- issues: Staff access issues (ALL)
DROP POLICY IF EXISTS "Staff access issues" ON public.issues;
CREATE POLICY "Staff access issues" ON public.issues FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- job_postings: Staff access job_postings (ALL)
DROP POLICY IF EXISTS "Staff access job_postings" ON public.job_postings;
CREATE POLICY "Staff access job_postings" ON public.job_postings FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- job_titles: Staff access job_titles (ALL)
DROP POLICY IF EXISTS "Staff access job_titles" ON public.job_titles;
CREATE POLICY "Staff access job_titles" ON public.job_titles FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- job_types: Admins can manage own business job types (ALL)
DROP POLICY IF EXISTS "Admins can manage own business job types" ON public.job_types;
CREATE POLICY "Admins can manage own business job types" ON public.job_types FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- job_types: Users can view own business job types (SELECT)
DROP POLICY IF EXISTS "Users can view own business job types" ON public.job_types;
CREATE POLICY "Users can view own business job types" ON public.job_types FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- kb_pages: Business members can view KB pages (SELECT)
DROP POLICY IF EXISTS "Business members can view KB pages" ON public.kb_pages;
CREATE POLICY "Business members can view KB pages" ON public.kb_pages FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- kb_spaces: Business members can manage KB (ALL)
DROP POLICY IF EXISTS "Business members can manage KB" ON public.kb_spaces;
CREATE POLICY "Business members can manage KB" ON public.kb_spaces FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text, 'manager'::text]))));

-- kb_spaces: Business members can view KB (SELECT)
DROP POLICY IF EXISTS "Business members can view KB" ON public.kb_spaces;
CREATE POLICY "Business members can view KB" ON public.kb_spaces FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- lab_samples: Staff access lab_samples (ALL)
DROP POLICY IF EXISTS "Staff access lab_samples" ON public.lab_samples;
CREATE POLICY "Staff access lab_samples" ON public.lab_samples FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- leave_types: Staff access leave_types (ALL)
DROP POLICY IF EXISTS "Staff access leave_types" ON public.leave_types;
CREATE POLICY "Staff access leave_types" ON public.leave_types FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- legal_cases: staff_access_legal_cases (ALL)
DROP POLICY IF EXISTS "staff_access_legal_cases" ON public.legal_cases;
CREATE POLICY "staff_access_legal_cases" ON public.legal_cases FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- legal_contracts: staff_access_legal_contracts (ALL)
DROP POLICY IF EXISTS "staff_access_legal_contracts" ON public.legal_contracts;
CREATE POLICY "staff_access_legal_contracts" ON public.legal_contracts FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- legal_obligations: staff_access_legal_obligations (ALL)
DROP POLICY IF EXISTS "staff_access_legal_obligations" ON public.legal_obligations;
CREATE POLICY "staff_access_legal_obligations" ON public.legal_obligations FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- liabilities: Staff can access liabilities (ALL)
DROP POLICY IF EXISTS "Staff can access liabilities" ON public.liabilities;
CREATE POLICY "Staff can access liabilities" ON public.liabilities FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- loans: Loans are viewable by business staff (SELECT)
DROP POLICY IF EXISTS "Loans are viewable by business staff" ON public.loans;
CREATE POLICY "Loans are viewable by business staff" ON public.loans FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- loans: Staff can access loans (ALL)
DROP POLICY IF EXISTS "Staff can access loans" ON public.loans;
CREATE POLICY "Staff can access loans" ON public.loans FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- meetings: Business members can view meetings (SELECT)
DROP POLICY IF EXISTS "Business members can view meetings" ON public.meetings;
CREATE POLICY "Business members can view meetings" ON public.meetings FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- monitors: Business members can manage monitors (ALL)
DROP POLICY IF EXISTS "Business members can manage monitors" ON public.monitors;
CREATE POLICY "Business members can manage monitors" ON public.monitors FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- monitors: Business members can view monitors (SELECT)
DROP POLICY IF EXISTS "Business members can view monitors" ON public.monitors;
CREATE POLICY "Business members can view monitors" ON public.monitors FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- organizational_memory: staff_access_organizational_memory (ALL)
DROP POLICY IF EXISTS "staff_access_organizational_memory" ON public.organizational_memory;
CREATE POLICY "staff_access_organizational_memory" ON public.organizational_memory FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- otp_requests: Business members can view OTP requests (SELECT)
DROP POLICY IF EXISTS "Business members can view OTP requests" ON public.otp_requests;
CREATE POLICY "Business members can view OTP requests" ON public.otp_requests FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- payroll_runs: Payroll viewable by owners (SELECT)
DROP POLICY IF EXISTS "Payroll viewable by owners" ON public.payroll_runs;
CREATE POLICY "Payroll viewable by owners" ON public.payroll_runs FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- payroll_runs: Staff can access payroll (ALL)
DROP POLICY IF EXISTS "Staff can access payroll" ON public.payroll_runs;
CREATE POLICY "Staff can access payroll" ON public.payroll_runs FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- pipeline_stages: Admins can manage own business pipeline stages (ALL)
DROP POLICY IF EXISTS "Admins can manage own business pipeline stages" ON public.pipeline_stages;
CREATE POLICY "Admins can manage own business pipeline stages" ON public.pipeline_stages FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- pipeline_stages: Users can view own business pipeline stages (SELECT)
DROP POLICY IF EXISTS "Users can view own business pipeline stages" ON public.pipeline_stages;
CREATE POLICY "Users can view own business pipeline stages" ON public.pipeline_stages FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- poll_votes: staff_access_poll_votes (ALL)
DROP POLICY IF EXISTS "staff_access_poll_votes" ON public.poll_votes;
CREATE POLICY "staff_access_poll_votes" ON public.poll_votes FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- polls: staff_access_polls (ALL)
DROP POLICY IF EXISTS "staff_access_polls" ON public.polls;
CREATE POLICY "staff_access_polls" ON public.polls FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- process_workflows: Staff access process_workflows (ALL)
DROP POLICY IF EXISTS "Staff access process_workflows" ON public.process_workflows;
CREATE POLICY "Staff access process_workflows" ON public.process_workflows FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- purchase_requests: staff_access_purchase_requests (ALL)
DROP POLICY IF EXISTS "staff_access_purchase_requests" ON public.purchase_requests;
CREATE POLICY "staff_access_purchase_requests" ON public.purchase_requests FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- qc_reports: Staff access qc_reports (ALL)
DROP POLICY IF EXISTS "Staff access qc_reports" ON public.qc_reports;
CREATE POLICY "Staff access qc_reports" ON public.qc_reports FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- quality_checks: Staff access quality_checks (ALL)
DROP POLICY IF EXISTS "Staff access quality_checks" ON public.quality_checks;
CREATE POLICY "Staff access quality_checks" ON public.quality_checks FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- rate_limits: Business staff can view limits (SELECT)
DROP POLICY IF EXISTS "Business staff can view limits" ON public.rate_limits;
CREATE POLICY "Business staff can view limits" ON public.rate_limits FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- reality_gaps: staff_access_reality_gaps (ALL)
DROP POLICY IF EXISTS "staff_access_reality_gaps" ON public.reality_gaps;
CREATE POLICY "staff_access_reality_gaps" ON public.reality_gaps FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- recruitment_stages: Staff access recruitment_stages (ALL)
DROP POLICY IF EXISTS "Staff access recruitment_stages" ON public.recruitment_stages;
CREATE POLICY "Staff access recruitment_stages" ON public.recruitment_stages FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- recurring_expenses: Staff can access recurring expenses (ALL)
DROP POLICY IF EXISTS "Staff can access recurring expenses" ON public.recurring_expenses;
CREATE POLICY "Staff can access recurring expenses" ON public.recurring_expenses FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- requisitions: Business members can view requisitions (SELECT)
DROP POLICY IF EXISTS "Business members can view requisitions" ON public.requisitions;
CREATE POLICY "Business members can view requisitions" ON public.requisitions FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- rfqs: staff_access_rfqs (ALL)
DROP POLICY IF EXISTS "staff_access_rfqs" ON public.rfqs;
CREATE POLICY "staff_access_rfqs" ON public.rfqs FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sales_targets: Staff access sales_targets (ALL)
DROP POLICY IF EXISTS "Staff access sales_targets" ON public.sales_targets;
CREATE POLICY "Staff access sales_targets" ON public.sales_targets FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- search_indexes: Business staff can search (SELECT)
DROP POLICY IF EXISTS "Business staff can search" ON public.search_indexes;
CREATE POLICY "Business staff can search" ON public.search_indexes FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sla_policies: Staff access sla_policies (ALL)
DROP POLICY IF EXISTS "Staff access sla_policies" ON public.sla_policies;
CREATE POLICY "Staff access sla_policies" ON public.sla_policies FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sms_campaigns: Staff access sms_campaigns (ALL)
DROP POLICY IF EXISTS "Staff access sms_campaigns" ON public.sms_campaigns;
CREATE POLICY "Staff access sms_campaigns" ON public.sms_campaigns FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sms_contacts: Staff access sms_contacts (ALL)
DROP POLICY IF EXISTS "Staff access sms_contacts" ON public.sms_contacts;
CREATE POLICY "Staff access sms_contacts" ON public.sms_contacts FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sms_integrations: Users can manage own business SMS integrations (ALL)
DROP POLICY IF EXISTS "Users can manage own business SMS integrations" ON public.sms_integrations;
CREATE POLICY "Users can manage own business SMS integrations" ON public.sms_integrations FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- sms_integrations: Users can view own business SMS integrations (SELECT)
DROP POLICY IF EXISTS "Users can view own business SMS integrations" ON public.sms_integrations;
CREATE POLICY "Users can view own business SMS integrations" ON public.sms_integrations FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sms_logs: Business members can view SMS logs (SELECT)
DROP POLICY IF EXISTS "Business members can view SMS logs" ON public.sms_logs;
CREATE POLICY "Business members can view SMS logs" ON public.sms_logs FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- sms_messages: Users can view own business SMS messages (SELECT)
DROP POLICY IF EXISTS "Users can view own business SMS messages" ON public.sms_messages;
CREATE POLICY "Users can view own business SMS messages" ON public.sms_messages FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- social_integrations: Users can manage own business social integrations (ALL)
DROP POLICY IF EXISTS "Users can manage own business social integrations" ON public.social_integrations;
CREATE POLICY "Users can manage own business social integrations" ON public.social_integrations FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- social_integrations: Users can view own business social integrations (SELECT)
DROP POLICY IF EXISTS "Users can view own business social integrations" ON public.social_integrations;
CREATE POLICY "Users can view own business social integrations" ON public.social_integrations FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- standard_procedures: Staff access standard_procedures (ALL)
DROP POLICY IF EXISTS "Staff access standard_procedures" ON public.standard_procedures;
CREATE POLICY "Staff access standard_procedures" ON public.standard_procedures FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- tasks: Business members can view tasks (SELECT)
DROP POLICY IF EXISTS "Business members can view tasks" ON public.tasks;
CREATE POLICY "Business members can view tasks" ON public.tasks FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- tasks: Staff can view business tasks (SELECT)
DROP POLICY IF EXISTS "Staff can view business tasks" ON public.tasks;
CREATE POLICY "Staff can view business tasks" ON public.tasks FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- tax_configurations: Staff access tax_configurations (ALL)
DROP POLICY IF EXISTS "Staff access tax_configurations" ON public.tax_configurations;
CREATE POLICY "Staff access tax_configurations" ON public.tax_configurations FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- tickets: Business members can manage tickets (ALL)
DROP POLICY IF EXISTS "Business members can manage tickets" ON public.tickets;
CREATE POLICY "Business members can manage tickets" ON public.tickets FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- tickets: Business members can view tickets (SELECT)
DROP POLICY IF EXISTS "Business members can view tickets" ON public.tickets;
CREATE POLICY "Business members can view tickets" ON public.tickets FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- time_entries: Business members can view time entries (SELECT)
DROP POLICY IF EXISTS "Business members can view time entries" ON public.time_entries;
CREATE POLICY "Business members can view time entries" ON public.time_entries FOR SELECT USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- time_entries: Staff can access time entries (ALL)
DROP POLICY IF EXISTS "Staff can access time entries" ON public.time_entries;
CREATE POLICY "Staff can access time entries" ON public.time_entries FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- validation_rules: Admins can manage rules (ALL)
DROP POLICY IF EXISTS "Admins can manage rules" ON public.validation_rules;
CREATE POLICY "Admins can manage rules" ON public.validation_rules FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs WHERE (cs.role = ANY (ARRAY['owner'::text, 'admin'::text]))));

-- vat_records: Staff access vat_records (ALL)
DROP POLICY IF EXISTS "Staff access vat_records" ON public.vat_records;
CREATE POLICY "Staff access vat_records" ON public.vat_records FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- wht_records: Staff access wht_records (ALL)
DROP POLICY IF EXISTS "Staff access wht_records" ON public.wht_records;
CREATE POLICY "Staff access wht_records" ON public.wht_records FOR ALL USING (business_id IN ( SELECT cs.business_id FROM public.get_current_staff() cs));

-- Verify every rewritten policy resolves through active membership.
DO $verify$
DECLARE v_bad text;
BEGIN
  SELECT string_agg(t.tbl || '.' || t.pol, ', ') INTO v_bad
  FROM (VALUES
    ('action_reversals', 'staff_access_action_reversals'),
    ('analytics_events', 'Admins can view all analytics'),
    ('analytics_events', 'Admins can view business analytics'),
    ('analytics_summary', 'Admins can view summary'),
    ('announcements', 'Staff access announcements'),
    ('assets', 'Assets are viewable by business staff'),
    ('assets', 'Staff can access assets'),
    ('audit_logs', 'Admins can view audit logs'),
    ('branches', 'Branches are viewable by business staff'),
    ('branches', 'Staff can access their business branches'),
    ('business_entitlements', 'Admins can manage business entitlements'),
    ('business_entitlements', 'Business members can view entitlements'),
    ('business_entitlements', 'Staff can read own business entitlements'),
    ('business_object_relations', 'Business admins can manage object relations'),
    ('business_object_relations', 'Business staff can view object relations'),
    ('business_objects', 'Business admins can manage object metadata'),
    ('business_objects', 'Business staff can view object metadata'),
    ('calibration_records', 'Staff access calibration_records'),
    ('channels', 'Admins can manage channels'),
    ('commission_rules', 'Staff access commission_rules'),
    ('commissions', 'Staff can access commissions'),
    ('company_documents', 'Staff access company_documents'),
    ('compliance_items', 'Staff access compliance_items'),
    ('cost_centers', 'Staff can access cost centers'),
    ('creditors', 'Staff access creditors'),
    ('currency_balances', 'Admins can manage balances'),
    ('currency_balances', 'Business staff can view balances'),
    ('deal_analytics', 'Staff access deal_analytics'),
    ('debtors', 'Staff access debtors'),
    ('decision_log', 'staff_access_decision_log'),
    ('delivery_orders', 'Staff access delivery_orders'),
    ('departments', 'Staff access departments'),
    ('document_folders', 'Business staff can view folders'),
    ('documents', 'Business staff can manage documents'),
    ('documents', 'Business staff can view documents'),
    ('equipment', 'Staff access equipment'),
    ('events', 'Business members can view events'),
    ('functional_roles', 'Admins can manage own business functional roles'),
    ('functional_roles', 'Users can view own business functional roles'),
    ('incidents', 'Business members can manage incidents'),
    ('incidents', 'Business members can view incidents'),
    ('inventory', 'Business members can manage inventory'),
    ('inventory', 'Business members can view inventory'),
    ('issues', 'Staff access issues'),
    ('job_postings', 'Staff access job_postings'),
    ('job_titles', 'Staff access job_titles'),
    ('job_types', 'Admins can manage own business job types'),
    ('job_types', 'Users can view own business job types'),
    ('kb_pages', 'Business members can view KB pages'),
    ('kb_spaces', 'Business members can manage KB'),
    ('kb_spaces', 'Business members can view KB'),
    ('lab_samples', 'Staff access lab_samples'),
    ('leave_types', 'Staff access leave_types'),
    ('legal_cases', 'staff_access_legal_cases'),
    ('legal_contracts', 'staff_access_legal_contracts'),
    ('legal_obligations', 'staff_access_legal_obligations'),
    ('liabilities', 'Staff can access liabilities'),
    ('loans', 'Loans are viewable by business staff'),
    ('loans', 'Staff can access loans'),
    ('meetings', 'Business members can view meetings'),
    ('monitors', 'Business members can manage monitors'),
    ('monitors', 'Business members can view monitors'),
    ('organizational_memory', 'staff_access_organizational_memory'),
    ('otp_requests', 'Business members can view OTP requests'),
    ('payroll_runs', 'Payroll viewable by owners'),
    ('payroll_runs', 'Staff can access payroll'),
    ('pipeline_stages', 'Admins can manage own business pipeline stages'),
    ('pipeline_stages', 'Users can view own business pipeline stages'),
    ('poll_votes', 'staff_access_poll_votes'),
    ('polls', 'staff_access_polls'),
    ('process_workflows', 'Staff access process_workflows'),
    ('purchase_requests', 'staff_access_purchase_requests'),
    ('qc_reports', 'Staff access qc_reports'),
    ('quality_checks', 'Staff access quality_checks'),
    ('rate_limits', 'Business staff can view limits'),
    ('reality_gaps', 'staff_access_reality_gaps'),
    ('recruitment_stages', 'Staff access recruitment_stages'),
    ('recurring_expenses', 'Staff can access recurring expenses'),
    ('requisitions', 'Business members can view requisitions'),
    ('rfqs', 'staff_access_rfqs'),
    ('sales_targets', 'Staff access sales_targets'),
    ('search_indexes', 'Business staff can search'),
    ('sla_policies', 'Staff access sla_policies'),
    ('sms_campaigns', 'Staff access sms_campaigns'),
    ('sms_contacts', 'Staff access sms_contacts'),
    ('sms_integrations', 'Users can manage own business SMS integrations'),
    ('sms_integrations', 'Users can view own business SMS integrations'),
    ('sms_logs', 'Business members can view SMS logs'),
    ('sms_messages', 'Users can view own business SMS messages'),
    ('social_integrations', 'Users can manage own business social integrations'),
    ('social_integrations', 'Users can view own business social integrations'),
    ('standard_procedures', 'Staff access standard_procedures'),
    ('tasks', 'Business members can view tasks'),
    ('tasks', 'Staff can view business tasks'),
    ('tax_configurations', 'Staff access tax_configurations'),
    ('tickets', 'Business members can manage tickets'),
    ('tickets', 'Business members can view tickets'),
    ('time_entries', 'Business members can view time entries'),
    ('time_entries', 'Staff can access time entries'),
    ('validation_rules', 'Admins can manage rules'),
    ('vat_records', 'Staff access vat_records'),
    ('wht_records', 'Staff access wht_records')
  ) AS t(tbl, pol)
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_policies p
    WHERE p.schemaname = 'public'
      AND p.tablename = t.tbl
      AND p.policyname = t.pol
      AND p.qual LIKE '%get_current_staff%'
  );
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'Policies still lack active membership: %', v_bad;
  END IF;
END
$verify$;
