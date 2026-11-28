-- Converge inventory_categories on fresh apply and replay.
-- The earlier guarded repair sorts before the table creator and therefore skips
-- this table on a fresh chain. This late additive repair runs after all creators.
ALTER TABLE public.inventory_categories
  ADD COLUMN IF NOT EXISTS color text,
  ADD COLUMN IF NOT EXISTS description text,
  ADD COLUMN IF NOT EXISTS icon text;
