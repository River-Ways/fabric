-- Register the Sarah daily quota objects added after the original contract seed.
-- Keep the original seed migration immutable: deployed databases have already
-- applied it, so new contract entries must arrive through an additive migration.

insert into public.integrity_rules(
  rule_key, name, description, severity, auto_repair, repair_action, contract
) values (
  'contract_table__sarah_daily_usage',
  'Contract: table sarah_daily_usage',
  'Production contract object defined in 20261117210000_sarah_atomic_daily_quota.sql',
  'warning',
  false,
  'apply_canonical_migration',
  '{"object_type":"table","object_name":"sarah_daily_usage","signatures":[],"repairable":true,"defined_in":"20261117210000_sarah_atomic_daily_quota.sql"}'::jsonb
)
on conflict(rule_key) do update
set contract = excluded.contract,
    contract_status = 'registered',
    updated_at = now();

insert into public.integrity_rules(
  rule_key, name, description, severity, auto_repair, repair_action, contract
) values (
  'contract_function__consume_sarah_daily_quota',
  'Contract: function consume_sarah_daily_quota',
  'Production contract object defined in 20261117210000_sarah_atomic_daily_quota.sql',
  'critical',
  false,
  'security_repair_required',
  '{"object_type":"function","object_name":"consume_sarah_daily_quota","signatures":["p_business_id uuid, p_limit int4"],"repairable":false,"defined_in":"20261117210000_sarah_atomic_daily_quota.sql"}'::jsonb
)
on conflict(rule_key) do update
set contract = excluded.contract,
    contract_status = 'registered',
    updated_at = now();
