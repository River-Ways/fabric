-- Restore columns whose earlier guarded repair runs before the table creator.
-- 998_create_all_missing_tables.sql creates inventory_categories after the
-- 20261008200500 shadowed-column repair. This forward-only closure therefore
-- runs last and makes clean apply and replay converge to the same schema.

DO $preflight$
BEGIN
  IF to_regclass('public.inventory_categories') IS NULL THEN
    RAISE EXCEPTION 'inventory_categories must exist before its column closure runs';
  END IF;
END
$preflight$;

ALTER TABLE public.inventory_categories
  ADD COLUMN IF NOT EXISTS color TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS icon TEXT;

DO $verify$
DECLARE
  v_missing text[];
BEGIN
  SELECT array_agg(required.column_name ORDER BY required.column_name)
    INTO v_missing
  FROM (VALUES ('color'), ('description'), ('icon')) AS required(column_name)
  WHERE NOT EXISTS (
    SELECT 1
    FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = 'inventory_categories'
      AND c.column_name = required.column_name
  );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'inventory_categories column closure incomplete: %',
      array_to_string(v_missing, ', ');
  END IF;
END
$verify$;
