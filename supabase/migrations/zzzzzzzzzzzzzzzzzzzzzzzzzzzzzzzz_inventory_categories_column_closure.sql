-- Repair inventory_categories columns after the legacy 998 creator.
--
-- 20261008200500_shadowed_column_repair.sql sorts before 998_create_all_missing_tables.sql.
-- Its guarded repair therefore returns on a fresh database, while the first
-- CREATE TABLE IF NOT EXISTS inventory_categories inside 998 creates the
-- minimal legacy shape. The later duplicate CREATE TABLE IF NOT EXISTS is a
-- no-op and cannot add description/color/icon. This late closure runs after
-- 998, so fresh apply and replay converge on the same table shape.

BEGIN;

DO $repair$
BEGIN
  IF to_regclass('public.inventory_categories') IS NULL THEN
    RAISE EXCEPTION 'inventory_categories column closure: creator migration did not create the table';
  END IF;

  ALTER TABLE public.inventory_categories
    ADD COLUMN IF NOT EXISTS description TEXT;
  ALTER TABLE public.inventory_categories
    ADD COLUMN IF NOT EXISTS color TEXT;
  ALTER TABLE public.inventory_categories
    ADD COLUMN IF NOT EXISTS icon TEXT;

  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_categories'
      AND column_name IN ('description', 'color', 'icon')
    GROUP BY table_name
    HAVING count(*) = 3
  ) THEN
    RAISE EXCEPTION 'inventory_categories column closure: expected columns are still missing';
  END IF;
END
$repair$;

COMMIT;
