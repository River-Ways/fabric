-- Fresh-apply and replay contract for inventory category metadata.
DO $test$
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
    RAISE EXCEPTION 'inventory_categories missing required columns: %',
      array_to_string(v_missing, ', ');
  END IF;
END
$test$;
