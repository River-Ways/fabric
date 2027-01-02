-- Register the security-sensitive platform lead capture contract objects.
-- Generated to match supabase/contract/production_contract.json.
INSERT INTO public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract)
VALUES ('contract_table__platform_leads','Contract: table platform_leads','Production contract object defined in 20270102160000_platform_lead_capture.sql','critical',false,'security_repair_required','{"object_type":"table","object_name":"platform_leads","signatures":[],"repairable":false,"defined_in":"20270102160000_platform_lead_capture.sql"}'::jsonb)
ON CONFLICT(rule_key) DO UPDATE SET contract=excluded.contract,contract_status='registered',updated_at=now();

INSERT INTO public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract)
VALUES ('contract_function__consume_platform_lead_rate_limit','Contract: function consume_platform_lead_rate_limit','Production contract object defined in 20270102160000_platform_lead_capture.sql','critical',false,'security_repair_required','{"object_type":"function","object_name":"consume_platform_lead_rate_limit","signatures":["p_identifier text"],"repairable":false,"defined_in":"20270102160000_platform_lead_capture.sql"}'::jsonb)
ON CONFLICT(rule_key) DO UPDATE SET contract=excluded.contract,contract_status='registered',updated_at=now();

INSERT INTO public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract)
VALUES ('contract_function__submit_platform_lead','Contract: function submit_platform_lead','Production contract object defined in 20270102160000_platform_lead_capture.sql','critical',false,'security_repair_required','{"object_type":"function","object_name":"submit_platform_lead","signatures":["p_request_id uuid, p_name text, p_email text, p_message text, p_source text"],"repairable":false,"defined_in":"20270102160000_platform_lead_capture.sql"}'::jsonb)
ON CONFLICT(rule_key) DO UPDATE SET contract=excluded.contract,contract_status='registered',updated_at=now();

INSERT INTO public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract)
VALUES ('contract_function__riverways_list_platform_leads','Contract: function riverways_list_platform_leads','Production contract object defined in 20270102160000_platform_lead_capture.sql','critical',false,'security_repair_required','{"object_type":"function","object_name":"riverways_list_platform_leads","signatures":[""],"repairable":false,"defined_in":"20270102160000_platform_lead_capture.sql"}'::jsonb)
ON CONFLICT(rule_key) DO UPDATE SET contract=excluded.contract,contract_status='registered',updated_at=now();

INSERT INTO public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract)
VALUES ('contract_table__platform_lead_rate_limits','Contract: table platform_lead_rate_limits','Production contract object defined in 20270102160000_platform_lead_capture.sql','critical',false,'security_repair_required','{"object_type":"table","object_name":"platform_lead_rate_limits","signatures":[],"repairable":false,"defined_in":"20270102160000_platform_lead_capture.sql"}'::jsonb)
ON CONFLICT(rule_key) DO UPDATE SET contract=excluded.contract,contract_status='registered',updated_at=now();
