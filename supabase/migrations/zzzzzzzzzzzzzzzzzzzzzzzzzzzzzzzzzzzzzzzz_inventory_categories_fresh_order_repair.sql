-- Repair inventory_categories after its canonical creator migration.
-- 20261008200500_shadowed_column_repair.sql sorts before 998_create_all_missing_tables.sql,
-- so its guarded repair is a no-op on a fresh database. This final repair runs after 998.
ALTER TABLE public.inventory_categories
  ADD COLUMN IF NOT EXISTS color TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS icon TEXT;
