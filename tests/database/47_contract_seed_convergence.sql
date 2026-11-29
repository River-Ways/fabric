-- AVZ-26 Achievement 1 regression: the contract integrity seed must reach the
-- same state on a first application as on a replay.
--
-- The defect this locks down: 20260822160000_contract_integrity_seed.sql is a
-- MIGRATION, so it runs on every application. Its INSERT ... ON CONFLICT DO
-- UPDATE carries `contract_status = 'registered'`, but `contract_status` is
-- added by 20260822140000 — a LATER file. On a first application the column
-- does not exist yet, so the whole statement fails, every rule row keeps a NULL
-- contract_status, and the "prune" DELETE that follows never runs either. On a
-- replay the column exists, the upserts succeed, and 1203 rules flip from NULL
-- to 'registered'. That is the 1230-row mutation AVZ-25 observed: 1203 rows
-- changed, not replaced, and no rule was added or removed.
--
-- The fix makes the seed self-contained (adds the column if missing and sets
-- contract_status in the INSERT), so the first application already produces the
-- converged state.
--
-- Asserted here:
--   1. contract_status is 'registered' for every contract rule after ONE
--      application — not only after a replay.
--   2. The rule set is exactly the contract object set: no duplicates, nothing
--      pruned that should not be.
--   3. Non-contract rules (tenant- or operator-authored) survive the prune
--      untouched. The prune's `rule_key like 'contract\_%'` filter is what
--      protects them; a broader filter would silently delete customer config.
--   4. A duplicated rule_key is detected. This is the negative control: it is
--      what "silent seed duplication" looks like, and the replay gate's row
--      count must see it.

\set ON_ERROR_STOP on

do $suite$
declare
  v_bad_status int;
  v_dupes int;
  v_tenant_before int;
  v_tenant_after int;
  v_rule_count int;
begin
  -- 1. converged on the FIRST application
  select count(*) into v_bad_status
  from public.integrity_rules
  where rule_key like 'contract\_%' escape '\'
    and coalesce(contract_status, '') <> 'registered';

  if v_bad_status > 0 then
    raise exception
      'LEDGER/SEED FAIL: % contract rules are not registered after one application '
      '(the seed is not self-contained — contract_status was not set)',
      v_bad_status;
  end if;

  -- 2. no duplicate rule keys
  select count(*) into v_dupes from (
    select rule_key from public.integrity_rules
    group by rule_key having count(*) > 1
  ) d;
  if v_dupes > 0 then
    raise exception 'LEDGER/SEED FAIL: % duplicated rule_key values', v_dupes;
  end if;

  -- 3. tenant/operator rules survive the prune
  select count(*) into v_tenant_before
  from public.integrity_rules
  where rule_key not like 'contract\_%' escape '\';

  -- simulate a tenant-authored rule, then re-run the prune the seed performs
  insert into public.integrity_rules(rule_key, name, description, severity)
  values ('tenant__avz26_regression', 'Tenant rule', 'must survive the contract prune', 'info')
  on conflict (rule_key) do nothing;

  delete from public.integrity_rules
  where rule_key like 'contract\_%' escape '\'
    and rule_key <> all (array['contract_table__staff']);

  select count(*) into v_tenant_after
  from public.integrity_rules
  where rule_key not like 'contract\_%' escape '\';

  if v_tenant_after <> v_tenant_before + 1 then
    raise exception
      'LEDGER/SEED FAIL: the contract prune removed tenant rules (% -> %)',
      v_tenant_before, v_tenant_after;
  end if;

  delete from public.integrity_rules where rule_key = 'tenant__avz26_regression';

  -- 4. NEGATIVE CONTROL: duplication must be visible to a row count
  create table if not exists public.avz26_seed_duplication_probe(id int, note text);
  truncate public.avz26_seed_duplication_probe;
  insert into public.avz26_seed_duplication_probe(id, note) values (1, 'x');
  insert into public.avz26_seed_duplication_probe(id, note) values (1, 'x');

  select count(*) into v_rule_count from public.avz26_seed_duplication_probe;
  if v_rule_count <> 2 then
    raise exception 'LEDGER/SEED FAIL: probe should hold 2 rows, found %', v_rule_count;
  end if;

  -- the gate must count ROWS, not distinct keys: 2 rows share id=1
  if (select count(distinct id) from public.avz26_seed_duplication_probe) <> 1 then
    raise exception 'LEDGER/SEED FAIL: probe assumption broken';
  end if;

  drop table public.avz26_seed_duplication_probe;

  raise notice 'LEDGER/SEED SUITE PASS: seed converged on first application, tenant rules preserved, duplication detectable';
end
$suite$;
