-- Enable live operational desk updates through Supabase Realtime.
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='operational_intelligence_cases') then
    alter publication supabase_realtime add table public.operational_intelligence_cases;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='operational_intelligence_case_actions') then
    alter publication supabase_realtime add table public.operational_intelligence_case_actions;
  end if;
end $$;
