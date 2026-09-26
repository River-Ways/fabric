-- Global business structure integrity contract.
-- This file documents the live checks used for migration 20260926224005/20260926224100.
-- Run against a disposable/test database with the same migrations.
begin;

do $test$
declare a record; b record; ok boolean := false;
begin
  select id, organization_id into a from public.businesses order by id limit 1;
  select id, organization_id into b from public.businesses where organization_id <> a.organization_id order by id limit 1;
  if a.id is null or b.id is null then raise exception 'Need at least two organizations'; end if;

  begin
    insert into public.legal_entities(organization_id,business_id,legal_name)
    values (a.organization_id,b.id,'__cross_org_probe__');
  exception when sqlstate '23514' then
    ok := true;
  end;

  if not ok then raise exception 'Cross-organization legal entity link was accepted'; end if;
end
$test$;

do $test$
declare a record; b record; ok boolean := false;
begin
  select id, organization_id into a from public.businesses order by id limit 1;
  select id, organization_id into b from public.businesses where organization_id <> a.organization_id order by id limit 1;
  begin
    insert into public.operating_units(organization_id,business_id,code,name)
    values (a.organization_id,b.id,'__cross_org_probe__','__cross_org_probe__');
  exception when sqlstate '23514' then
    ok := true;
  end;
  if not ok then raise exception 'Cross-organization operating unit link was accepted'; end if;
end
$test$;

select
  (select count(*) from public.businesses) as businesses,
  (select count(*) from public.legal_entities) as legal_entities,
  (select count(*) from public.operating_units) as operating_units,
  (select count(*) from public.businesses b left join public.legal_entities le on le.business_id=b.id where le.id is null) as businesses_without_legal_entity,
  (select count(*) from public.businesses b left join public.operating_units ou on ou.business_id=b.id where ou.id is null) as businesses_without_operating_unit;

rollback;
