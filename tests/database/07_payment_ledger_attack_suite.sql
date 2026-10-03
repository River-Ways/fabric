-- RED TEAM REGRESSION — payment ledger mutation boundary
DO $$
BEGIN
  IF has_table_privilege('authenticated','public.payments','INSERT')
     OR has_table_privilege('authenticated','public.payments','UPDATE')
     OR has_table_privilege('authenticated','public.payments','DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can directly mutate payments';
  END IF;
  IF has_table_privilege('anon','public.payments','SELECT')
     OR has_table_privilege('anon','public.payments','INSERT')
     OR has_table_privilege('anon','public.payments','UPDATE')
     OR has_table_privilege('anon','public.payments','DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon has payments table access';
  END IF;
  IF NOT has_table_privilege('authenticated','public.payments','SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost payment ledger read access';
  END IF;
END $$;