-- Repository copy of the production full-data-export closeout migration.
alter table public.data_exports
  add column if not exists export_version text not null default 'business-v1',
  add column if not exists export_scope text not null default 'business',
  add column if not exists included_tables jsonb not null default '[]'::jsonb,
  add column if not exists excluded_tables jsonb not null default '[]'::jsonb;
alter table public.data_exports
  alter column record_count type bigint using record_count::bigint;
create index if not exists idx_data_exports_business_created
  on public.data_exports(business_id, created_at desc);
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('data-exports','data-exports',false,52428800,array['application/gzip','application/x-gzip','application/json','application/x-ndjson'])
on conflict (id) do update set public=false,file_size_limit=52428800,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Users can read own data exports" on storage.objects;
create policy "Users can read own data exports" on storage.objects for select to authenticated using (bucket_id='data-exports' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Users can upload own data exports" on storage.objects;
create policy "Users can upload own data exports" on storage.objects for insert to authenticated with check (bucket_id='data-exports' and (storage.foldername(name))[1]=(select auth.uid())::text);
create or replace function public.list_exportable_business_tables()
returns table(table_name text) language sql security definer set search_path=public,pg_temp as $$
select c.table_name from information_schema.columns c join information_schema.tables t on t.table_schema=c.table_schema and t.table_name=c.table_name
where c.table_schema='public' and t.table_type='BASE TABLE' and c.column_name='business_id'
and c.table_name not in ('audit_logs','data_exports','api_keys','payment_gateways','payment_providers','sso_connections','sso_providers','social_integrations','sms_integrations','integrations','webhooks','business_entitlements','business_subscriptions')
order by c.table_name; $$;
revoke all on function public.list_exportable_business_tables() from public,anon,authenticated;
grant execute on function public.list_exportable_business_tables() to authenticated;
