-- 030_column_precondition_repair.sql
--
-- Additive repair for columns that a later migration references but that never
-- landed on a database whose tables were created earlier under a different shape.
--
-- WHY THIS EXISTS. These columns are declared inside `CREATE TABLE IF NOT EXISTS`
-- blocks. Where such a table already existed, the declaration was a silent no-op
-- and the column was never created; a later migration then references it and
-- aborts. Under `ON_ERROR_STOP=1` every statement after that abort is skipped, so
-- the migration is truncated — not merely degraded. Measured on a
-- production-faithful replica: 9 of 25 plan-file aborts are this class, and
-- `998_create_all_missing_tables.sql` alone loses its entire remainder to it.
--
-- Position: sorts before 031, the earliest file that references one of these
-- columns. On production every target table already exists, so every guard fires
-- and every column is added before the first reference. On a fresh database the
-- table may not exist yet and the guard skips — which is correct, because the
-- later `CREATE TABLE` then supplies the column itself. Both paths converge.
--
-- Every statement is guarded on table existence and uses ADD COLUMN IF NOT
-- EXISTS, so this file is idempotent and safe to re-apply.

DO $repair$
DECLARE
  -- (table, column, type, add only when the table exists)
  targets text[][] := ARRAY[
    ['teams',              'code',               'text'],
    ['inventory',          'quantity',           'integer DEFAULT 0'],
    ['inventory',          'reorder_level',      'integer DEFAULT 0'],
    ['staff',              'functional_role_id', 'uuid'],
    ['approval_actions',   'approval_id',        'uuid'],
    ['approval_actions',   'approver_id',        'uuid'],
    ['approval_actions',   'step',               'integer'],
    ['approval_actions',   'action',             'text'],
    ['assets',             'branch_id',          'uuid'],
    ['meeting_captures',   'creator_id',         'uuid'],
    ['maintenance_records','completed_date',     'timestamptz']
  ];
  t text[];
BEGIN
  FOREACH t SLICE 1 IN ARRAY targets LOOP
    -- Only act when the table exists; otherwise the table's own CREATE TABLE
    -- (later in the chain) supplies the column.
    IF to_regclass(format('public.%I', t[1])) IS NULL THEN
      CONTINUE;
    END IF;
    -- Column types come from the canonical definition of each table, so a
    -- repaired column is indistinguishable from one created normally.
    EXECUTE format(
      'ALTER TABLE public.%I ADD COLUMN IF NOT EXISTS %I %s',
      t[1], t[2], t[3]
    );
  END LOOP;
END
$repair$;

-- Foreign keys are added separately and guarded, because ADD CONSTRAINT has no
-- IF NOT EXISTS form. Only applied where the referencing table exists and the
-- referenced table exists; skipped otherwise.
DO $fk$
DECLARE
  fks text[][] := ARRAY[
    ['approval_actions', 'approval_id', 'approvals', 'id', 'CASCADE'],
    ['approval_actions', 'approver_id', 'staff',     'id', 'SET NULL'],
    ['assets',           'branch_id',   'branches',  'id', 'SET NULL'],
    ['staff',            'functional_role_id', 'functional_roles', 'id', 'SET NULL']
  ];
  f text[];
  cname text;
BEGIN
  FOREACH f SLICE 1 IN ARRAY fks LOOP
    IF to_regclass(format('public.%I', f[1])) IS NULL
       OR to_regclass(format('public.%I', f[3])) IS NULL THEN
      CONTINUE;
    END IF;
    cname := format('%s_%s_fkey', f[1], f[2]);
    IF NOT EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conname = cname
        AND conrelid = to_regclass(format('public.%I', f[1]))
    ) THEN
      BEGIN
        EXECUTE format(
          'ALTER TABLE public.%I ADD CONSTRAINT %I FOREIGN KEY (%I) REFERENCES public.%I(%I) ON DELETE %s',
          f[1], cname, f[2], f[3], f[4], f[5]
        );
      EXCEPTION WHEN others THEN
        -- A pre-existing FK under another name, or rows that violate it. The
        -- column repair above is the requirement; the constraint is best-effort.
        NULL;
      END;
    END IF;
  END LOOP;
END
$fk$;
