-- zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql
--
-- COL-05: `departments` carries duplicate representations of the same two facts
-- and a redundant third. Measured on the chain:
--
--   parent_department_id  and  parent_id   (the parent department)
--   head_staff_id         and  head_id     (the department head)
--   manager_id                            (a third "who leads this" column)
--
-- All three pairs currently hold 0 divergent rows, so this is latent, not an
-- active corruption. It is a defect anyway because two writers can disagree:
-- the frontend reads `head_id` (Organization.tsx, Departments.tsx) while the
-- more descriptive name for the same fact is `head_staff_id`, and any writer
-- that picks the other column silently produces a department whose head is
-- invisible in the UI.
--
-- WHAT THIS DOES, AND DELIBERATELY DOES NOT DO
-- Retiring a column is a destructive change that needs the production data and
-- a reviewed migration; the ledger's own acceptance criterion is narrower --
-- "no divergent rows and a single writer path". This file delivers exactly that
-- without dropping anything: a BEFORE INSERT/UPDATE trigger makes the duplicate
-- pair agree on every write, whichever side the writer set. The columns stay
-- readable, so no existing query breaks, and divergence becomes impossible.
--
-- Precedence when both sides are supplied and disagree: the descriptive
-- canonical name wins (`head_staff_id` over `head_id`), and a NOTICE records the
-- override so the mismatch is visible rather than silent. `manager_id` is left
-- alone -- it is a distinct concept (line manager) that the schema keeps
-- separately from the department head, and folding them together would invent a
-- semantic that no caller asked for.

create or replace function public.sync_department_duplicate_columns()
returns trigger
language plpgsql
as $fn$
begin
  -- parent pair
  if new.parent_department_id is null and new.parent_id is not null then
    new.parent_department_id := new.parent_id;
  elsif new.parent_id is null and new.parent_department_id is not null then
    new.parent_id := new.parent_department_id;
  elsif new.parent_department_id is distinct from new.parent_id then
    raise notice 'departments(%): parent_department_id and parent_id disagreed; using parent_department_id', coalesce(new.id::text, '<new>');
    new.parent_id := new.parent_department_id;
  end if;

  -- head pair
  if new.head_staff_id is null and new.head_id is not null then
    new.head_staff_id := new.head_id;
  elsif new.head_id is null and new.head_staff_id is not null then
    new.head_id := new.head_staff_id;
  elsif new.head_staff_id is distinct from new.head_id then
    raise notice 'departments(%): head_staff_id and head_id disagreed; using head_staff_id', coalesce(new.id::text, '<new>');
    new.head_id := new.head_staff_id;
  end if;

  return new;
end
$fn$;

drop trigger if exists sync_department_duplicate_columns_trg on public.departments;
create trigger sync_department_duplicate_columns_trg
  before insert or update on public.departments
  for each row execute function public.sync_department_duplicate_columns();

-- Repair any row that already diverged before the guard existed. The guard
-- above only fires on future writes.
update public.departments
set parent_id = parent_department_id
where parent_department_id is distinct from parent_id;

update public.departments
set head_id = head_staff_id
where head_staff_id is distinct from head_id;

-- Self-assert: no divergent row may remain.
do $do$
declare
  v_parent int;
  v_head int;
begin
  select count(*) into v_parent from public.departments where parent_department_id is distinct from parent_id;
  select count(*) into v_head from public.departments where head_staff_id is distinct from head_id;
  if v_parent > 0 or v_head > 0 then
    raise exception 'departments duplicate columns still diverge: parent=%, head=%', v_parent, v_head;
  end if;
end
$do$;
