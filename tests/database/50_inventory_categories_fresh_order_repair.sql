-- Fresh-apply regression for the inventory_categories migration ordering defect.
-- The 20261008200500 repair sorts before the table creator in 998, so these
-- columns must be supplied by the final z-prefixed repair on a fresh database.
DO $test$
DECLARE
  v_missing text[];
BEGIN
  SELECT ARRAY_AGG(required.column_name ORDER BY required.column_name)
    INTO v_missing
    FROM (VALUES ('color'), ('description'), ('icon')) AS required(column_name)
   WHERE NOT EXISTS (
     SELECT 1
       FROM information_schema.columns c
      WHERE c.table_schema = 'public'
        AND c.table_name = 'inventory_categories'
        AND c.column_name = required.column_name
        AND c.data_type = 'text'
   );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'inventory_categories missing expected TEXT columns: %', v_missing;
  END IF;
END
$test$;
