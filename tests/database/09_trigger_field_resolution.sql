-- Trigger field resolution + 998 shadowed-column contract.
--
-- Locks the defects found by the Huly/Horilla depth benchmark, both of which were
-- invisible to every existing gate because they are runtime-only:
--
--   1. emit_inventory_low named columns that do not exist on products
--      (quantity / reorder_level / reorder_point). plpgsql resolves a record
--      field at execution time and COALESCE evaluates every argument, so the
--      absent columns were resolved on EVERY write — every product INSERT failed
--      with `column "quantity" not found in data type products`. The trigger is
--      attached for INSERT and UPDATE, so no product row could be created.
--
--   2. 998_create_all_missing_tables.sql declares its schema with
--      CREATE TABLE IF NOT EXISTS, which is a silent no-op for every table an
--      earlier migration already created. tasks.project_id (the Task -> Project
--      link), user_achievements.progress_* and several other columns never
--      landed, so the corresponding app writes failed.
--
-- Both are asserted here against the full migration chain, so a future edit that
-- reintroduces either one fails this suite rather than production.
\set ON_ERROR_STOP on

-- ---------------------------------------------------------------- fixtures
-- A fresh organization + business per run, so the suite is re-runnable without
-- deleting anything. Teardown is deliberately avoided: audit_row_change writes an
-- audit_logs row for a deleted business, and that insert violates
-- audit_logs_business_id_fkey while the parent row is still being removed. Every
-- assertion below is scoped to this run's business, so isolation replaces cleanup.
do $fix$
declare
  v_org uuid;
  v_biz uuid;
  v_run text := substr(gen_random_uuid()::text, 1, 8);
begin
  insert into public.organizations (name) values ('trigfix-co-' || v_run) returning id into v_org;
  insert into public.businesses (name, organization_id)
  values ('trigfix-biz-' || v_run, v_org) returning id into v_biz;
  perform set_config('trigfix.biz', v_biz::text, false);
  perform set_config('trigfix.run', v_run, false);
end
$fix$;

-- ------------------------------------- 1. product writes must not be blocked
-- A plain product insert previously raised `column "quantity" not found in data
-- type products`. Any failure here means the trigger is naming a column that does
-- not exist on products again.
do $probe$
declare
  v_biz uuid := current_setting('trigfix.biz')::uuid;
  v_prod uuid;
begin
  insert into public.products (business_id, name, price, stock)
  values (v_biz, 'healthy', 10, 100) returning id into v_prod;

  update public.products set stock = 50 where id = v_prod;

  raise notice 'OK  products INSERT and UPDATE both succeeded';
exception when others then
  raise exception 'products write is blocked by the inventory trigger: %', sqlerrm;
end
$probe$;

-- ------------------------- 2. InventoryLow still fires, and only on a crossing
do $emit$
declare
  v_biz uuid := current_setting('trigfix.biz')::uuid;
  v_prod uuid;
  v_n int;
begin
  insert into public.products (business_id, name, price, stock, low_stock_threshold)
  values (v_biz, 'crossing', 10, 50, 5) returning id into v_prod;

  select count(*) into v_n from public.business_events
   where business_id = v_biz and event_type = 'InventoryLow';
  if v_n <> 0 then
    raise exception 'InventoryLow fired while stock was above the threshold (%)', v_n;
  end if;

  update public.products set stock = 2 where id = v_prod;
  select count(*) into v_n from public.business_events
   where business_id = v_biz and event_type = 'InventoryLow';
  if v_n <> 1 then
    raise exception 'crossing the threshold did not emit exactly one InventoryLow (got %)', v_n;
  end if;

  -- A further write while already low must not re-emit (anti-spam).
  update public.products set name = 'renamed' where id = v_prod;
  select count(*) into v_n from public.business_events
   where business_id = v_biz and event_type = 'InventoryLow';
  if v_n <> 1 then
    raise exception 'InventoryLow re-emitted on a non-crossing write (got %)', v_n;
  end if;

  raise notice 'OK  InventoryLow fires once on a crossing and not on a touch';
end
$emit$;

-- --------------------------- 3. the 998-intended columns the app writes exist
do $cols$
declare
  v_missing text;
begin
  select string_agg(c.tbl || '.' || c.col, ', ' order by c.tbl, c.col)
    into v_missing
    from (values
      ('tasks', 'project_id'), ('tasks', 'completed'),
      ('user_achievements', 'progress_current'),
      ('user_achievements', 'progress_target'),
      ('user_achievements', 'progress_percent'),
      ('user_achievements', 'xp_reward'),
      ('user_achievements', 'description'),
      ('tickets', 'created_by'),
      ('user_learning', 'business_id'),
      ('user_learning', 'learning_data'),
      ('user_xp', 'xp'),
      ('stock_movements', 'movement_type'),
      ('stock_movements', 'quantity')
    ) as c(tbl, col)
   where not exists (
     select 1 from information_schema.columns ic
      where ic.table_schema = 'public'
        and ic.table_name = c.tbl
        and ic.column_name = c.col
   );
  if v_missing is not null then
    raise exception '998-intended columns are still missing: %', v_missing;
  end if;
  raise notice 'OK  every app-referenced 998 column exists';
end
$cols$;

-- --------------- 4. the Task -> Project relationship is usable end to end
do $link$
declare
  v_biz uuid := current_setting('trigfix.biz')::uuid;
  v_proj uuid;
  v_task uuid;
  v_found uuid;
begin
  insert into public.projects (business_id, name) values (v_biz, 'linked') returning id into v_proj;
  insert into public.tasks (business_id, project_id, title, status)
  values (v_biz, v_proj, 'linked task', 'todo') returning id into v_task;

  select project_id into v_found from public.tasks where id = v_task;
  if v_found is distinct from v_proj then
    raise exception 'task did not retain its project link (got %)', v_found;
  end if;
  raise notice 'OK  task -> project relationship persists';
end
$link$;

-- -------- 5. the achievement upsert resolves on conflict (unique key exists)
do $upsert$
declare
  v_uid uuid := gen_random_uuid();
begin
  insert into auth.users (id, email) values (v_uid, 'trigfix-' || current_setting('trigfix.run') || '@example.com');

  insert into public.user_achievements (user_id, achievement_key, progress_current, progress_target)
  values (v_uid, 'first_deal', 1, 5)
  on conflict (user_id, achievement_key) do update
    set progress_current = excluded.progress_current;

  insert into public.user_achievements (user_id, achievement_key, progress_current, progress_target)
  values (v_uid, 'first_deal', 3, 5)
  on conflict (user_id, achievement_key) do update
    set progress_current = excluded.progress_current;

  if (select count(*) from public.user_achievements
       where user_id = v_uid and achievement_key = 'first_deal') <> 1 then
    raise exception 'achievement upsert did not converge on one row';
  end if;
  if (select progress_current from public.user_achievements
       where user_id = v_uid and achievement_key = 'first_deal') <> 3 then
    raise exception 'achievement upsert did not update progress';
  end if;
  raise notice 'OK  achievement upsert resolves on conflict and updates in place';
end
$upsert$;

-- ---------------- 6. writes to every trigger-bearing table succeed
-- The dynamic half of the guard, and the one that actually proves the defect is
-- gone. plpgsql resolves record fields at execution time, so no type checker can
-- see this class — the only reliable detection is to perform the write.
do $writes$
declare
  v_biz uuid := current_setting('trigfix.biz')::uuid;
  -- A per-run identity: the email must be unique, and section 5 already claimed
  -- the fixed address for its upsert probe.
  v_uid uuid := gen_random_uuid();
  v_inv uuid;
  v_camp uuid;
begin
  insert into auth.users (id, email)
  values (v_uid, 'trigfix-writes-' || v_uid || '@example.com');

  -- products: the table that was fully blocked (INSERT + UPDATE trigger).
  insert into public.products (business_id, name, price, stock) values (v_biz, 'w1', 5, 1);
  raise notice 'OK  products INSERT';

  -- invoices UPDATE -> paid (emit_payment_received has an invoices branch).
  insert into public.invoices (business_id, client_name, total, status)
  values (v_biz, 'w', 10, 'sent') returning id into v_inv;
  update public.invoices set status = 'paid' where id = v_inv;
  raise notice 'OK  invoices UPDATE to paid';

  -- payments INSERT (the other branch of the same function).
  insert into public.payments (business_id, amount, status) values (v_biz, 5, 'completed');
  raise notice 'OK  payments INSERT';

  -- email_campaigns UPDATE -> sent (emit_campaign_converted).
  insert into public.email_campaigns (business_id, name, subject, content_html, status)
  values (v_biz, 'w', 's', '<p>x</p>', 'draft') returning id into v_camp;
  update public.email_campaigns set status = 'sent' where id = v_camp;
  raise notice 'OK  email_campaigns UPDATE to sent';

  -- staff INSERT + status transition. The trigger is attached to status,
  -- not active; updating active alone would not exercise EmployeeExited.
  declare v_staff uuid; v_has_status boolean; v_event_count integer;
  begin
    insert into public.staff (business_id, user_id, email, name, full_name, role)
    values (v_biz, v_uid, 'trigfix-' || current_setting('trigfix.run') || '@example.com', 'w', 'W', 'staff')
    returning id into v_staff;

    select exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'staff' and column_name = 'status'
    ) into v_has_status;

    select count(*) into v_event_count
    from public.business_events
    where business_id = v_biz and event_type = 'EmployeeJoined' and entity_id = v_staff;
    if v_event_count <> 1 then
      raise exception 'staff INSERT did not emit exactly one EmployeeJoined event (got %)', v_event_count;
    end if;

    if v_has_status then
      execute 'UPDATE public.staff SET status = ''inactive'' WHERE id = $1' using v_staff;
      select count(*) into v_event_count
      from public.business_events
      where business_id = v_biz and event_type = 'EmployeeExited' and entity_id = v_staff;
      if v_event_count <> 1 then
        raise exception 'staff status transition did not emit exactly one EmployeeExited event (got %)', v_event_count;
      end if;
    end if;
  end;
  raise notice 'OK  staff INSERT and status-triggered event';
end
$writes$;

-- --------- 7. static guard: unguarded functions name only real columns
-- A narrower static companion to the dynamic check above. It reports a missing
-- column ONLY for functions that neither branch on TG_TABLE_NAME nor catch
-- undefined_column: those apply every (NEW)/(OLD) reference to each firing table,
-- so an absent column is a genuine defect. Two deliberate patterns are exempt:
--   * a TG_TABLE_NAME branch may name a column valid in one branch and absent in
--     another (emit_payment_received naming invoices.amount from the payments
--     branch);
--   * an `EXCEPTION WHEN undefined_column` handler is an explicit, intentional
--     "read this column only if it exists" fallback (emit_staff_event).
-- For both, the dynamic checks in section 6 are the real proof.
do $scan$
declare
  bad record;
  v_bad text := '';
begin
  for bad in
    with fns as (
      select c.relname as tbl, p.proname, p.prosrc
        from pg_trigger t
        join pg_proc p on p.oid = t.tgfoid
        join pg_class c on c.oid = t.tgrelid
        join pg_namespace n on n.oid = c.relnamespace
       where not t.tgisinternal
         and n.nspname = 'public'
         and p.prosrc like '%(NEW).%'
         and p.prosrc not like '%TG_TABLE_NAME%'
         and p.prosrc not like '%undefined_column%'
    ), refs as (
      select distinct tbl, proname,
             (regexp_matches(prosrc, '\((?:NEW|OLD)\)\.([a-z_][a-z0-9_]*)', 'g'))[1] as col
        from fns
    )
    select r.tbl, r.proname, r.col
      from refs r
     where not exists (
       select 1 from information_schema.columns ic
        where ic.table_name = r.tbl and ic.column_name = r.col
     )
     order by 1, 2, 3
  loop
    v_bad := v_bad || bad.tbl || '.' || bad.col || ' (' || bad.proname || '); ';
  end loop;

  if v_bad <> '' then
    raise exception 'a trigger function with no TG_TABLE_NAME branch reads a field absent from its table: %', v_bad;
  end if;
  raise notice 'OK  no unguarded trigger reads a non-existent field';
end
$scan$;

-- ---------------- 8. the inventory branch is exercised, not dead code
-- emit_inventory_low serves two stock models but the trigger is attached only to
-- products, so its inventory branch never runs in production. That is exactly how
-- a field reference can sit broken and unnoticed — the original defect was the
-- same shape. Attach the trigger to inventory and perform a real write.
do $invbranch$
declare
  v_biz uuid := current_setting('trigfix.biz')::uuid;
  v_inv uuid;
  v_n int;
begin
  create trigger trg_inv_probe
    after insert or update on public.inventory
    for each row execute function public.emit_inventory_low();

  begin
    insert into public.inventory (business_id, sku, name, quantity, reorder_level)
    values (v_biz, 'SKU-' || substr(gen_random_uuid()::text, 1, 8), 'probe', 50, 5)
    returning id into v_inv;

    update public.inventory set quantity = 1 where id = v_inv;

    -- Scoped to this inventory row. Earlier sections emit InventoryLow for their
    -- own products in the same business, so counting the business's events would
    -- count those too.
    select count(*) into v_n from public.business_events
     where business_id = v_biz
       and event_type = 'InventoryLow'
       and entity_id = v_inv;

    if v_n <> 1 then
      raise exception 'inventory branch: expected 1 InventoryLow event for the row, got %', v_n;
    end if;
  exception when others then
    drop trigger if exists trg_inv_probe on public.inventory;
    raise exception 'inventory branch of emit_inventory_low is broken: % (%)', sqlerrm, sqlstate;
  end;

  drop trigger trg_inv_probe on public.inventory;
  raise notice 'OK  inventory branch writes and emits on crossing';
end
$invbranch$;

select 'ALL TRIGGER FIELD-RESOLUTION CHECKS PASSED' as result;
