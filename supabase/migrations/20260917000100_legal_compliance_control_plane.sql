create extension if not exists pgcrypto;

create table if not exists public.legal_documents (id uuid primary key default gen_random_uuid(), slug text not null, document_type text not null check (document_type in ('terms','eula','privacy','dpa','acceptable_use','refunds','cookies','ai','recording','ip','security','retention','subprocessors','sla','msa')), title text not null, version text not null, jurisdiction text not null default 'global', effective_at timestamptz not null default now(), content_markdown text not null, is_public boolean not null default true, created_at timestamptz not null default now(), unique(slug,version,jurisdiction));
create table if not exists public.legal_acceptances (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, business_id uuid null, document_id uuid not null references public.legal_documents(id) on delete restrict, document_version text not null, accepted_at timestamptz not null default now(), source text not null default 'app', ip_address inet, user_agent text, unique(user_id,business_id,document_id,document_version));
create table if not exists public.privacy_consents (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, business_id uuid null, purpose text not null check (purpose in ('essential','analytics','marketing','ai_processing','recording','personalization','third_party_sharing')), granted boolean not null, policy_version text not null, decided_at timestamptz not null default now(), source text not null default 'app');
create table if not exists public.privacy_requests (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, business_id uuid null, request_type text not null check (request_type in ('access','export','rectification','restriction','objection','erasure','portability')), status text not null default 'received' check (status in ('received','processing','completed','rejected','cancelled')), requested_at timestamptz not null default now(), completed_at timestamptz, notes text);
create table if not exists public.account_deletion_requests (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, status text not null default 'requested' check (status in ('requested','processing','scheduled','completed','cancelled','blocked')), requested_at timestamptz not null default now(), scheduled_for timestamptz, completed_at timestamptz, reason text, created_by uuid references auth.users(id));
create table if not exists public.recording_consents (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, business_id uuid null, meeting_id uuid null, consent_type text not null check (consent_type in ('audio','video','transcript')), granted boolean not null, decided_at timestamptz not null default now(), policy_version text not null default '1.0');
create table if not exists public.avenize_retention_rules (id uuid primary key default gen_random_uuid(), data_class text not null unique, retention_days integer, legal_hold_allowed boolean not null default true, deletion_behavior text not null, description text, updated_at timestamptz not null default now());
create table if not exists public.avenize_subprocessors (id uuid primary key default gen_random_uuid(), provider_name text not null unique, service_description text not null, processing_purposes text[] not null default '{}', data_categories text[] not null default '{}', regions text[] not null default '{}', privacy_url text, status text not null default 'active' check (status in ('active','pending','retired')), effective_at timestamptz not null default now(), retired_at timestamptz);

alter table public.legal_documents enable row level security;
alter table public.legal_acceptances enable row level security;
alter table public.privacy_consents enable row level security;
alter table public.privacy_requests enable row level security;
alter table public.account_deletion_requests enable row level security;
alter table public.recording_consents enable row level security;
alter table public.avenize_retention_rules enable row level security;
alter table public.avenize_subprocessors enable row level security;

drop policy if exists legal_documents_public_read on public.legal_documents;
create policy legal_documents_public_read on public.legal_documents for select to anon, authenticated using (is_public=true);
drop policy if exists legal_acceptances_own on public.legal_acceptances;
create policy legal_acceptances_own on public.legal_acceptances for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists legal_acceptances_insert_own on public.legal_acceptances;
create policy legal_acceptances_insert_own on public.legal_acceptances for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists privacy_consents_own on public.privacy_consents;
create policy privacy_consents_own on public.privacy_consents for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists privacy_consents_insert_own on public.privacy_consents;
create policy privacy_consents_insert_own on public.privacy_consents for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists privacy_requests_own on public.privacy_requests;
create policy privacy_requests_own on public.privacy_requests for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists privacy_requests_insert_own on public.privacy_requests;
create policy privacy_requests_insert_own on public.privacy_requests for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists deletion_requests_own on public.account_deletion_requests;
create policy deletion_requests_own on public.account_deletion_requests for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists recording_consents_own on public.recording_consents;
create policy recording_consents_own on public.recording_consents for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists recording_consents_insert_own on public.recording_consents;
create policy recording_consents_insert_own on public.recording_consents for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists retention_public_read on public.avenize_retention_rules;
create policy retention_public_read on public.avenize_retention_rules for select to authenticated using (true);
drop policy if exists subprocessors_public_read on public.avenize_subprocessors;
create policy subprocessors_public_read on public.avenize_subprocessors for select to anon, authenticated using (status='active');

create or replace function public.request_account_deletion(p_reason text default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); req_id uuid;
begin
 if uid is null then raise exception 'authentication required'; end if;
 if exists(select 1 from public.account_deletion_requests where user_id=uid and status in ('requested','processing','scheduled')) then return jsonb_build_object('ok',true,'status','already_requested'); end if;
 insert into public.account_deletion_requests(user_id,reason,created_by) values(uid,nullif(trim(p_reason),''),uid) returning id into req_id;
 insert into public.privacy_requests(user_id,request_type,notes) values(uid,'erasure','Account deletion initiated in-app; process according to retention and legal-hold rules.');
 return jsonb_build_object('ok',true,'status','requested','request_id',req_id);
end; $$;
revoke all on function public.request_account_deletion(text) from public;
grant execute on function public.request_account_deletion(text) to authenticated;

insert into public.avenize_retention_rules(data_class,retention_days,deletion_behavior,description) values
('account_profile',null,'delete_or_anonymize','Delete personal account data unless legally required to retain it.'),
('business_records',2555,'retain_or_export_then_delete','Customer business records follow the organization retention schedule and legal holds.'),
('billing_records',2555,'retain_for_legal_tax_obligations','Retain only as required for accounting, tax, fraud and legal obligations.'),
('audit_logs',2555,'restricted_retention','Security and audit evidence is access-restricted and retained according to the applicable schedule.'),
('recordings_transcripts',365,'delete','Meeting recordings and transcripts should have explicit retention and owner controls.'),
('security_logs',365,'delete_or_anonymize','Operational security telemetry is retained only as needed for security and reliability.')
on conflict(data_class) do update set retention_days=excluded.retention_days,deletion_behavior=excluded.deletion_behavior,description=excluded.description,updated_at=now();

insert into public.avenize_subprocessors(provider_name,service_description,processing_purposes,data_categories,regions,privacy_url,status) values
('Supabase','Database, authentication, storage and application infrastructure','{hosting,authentication,storage,security}','{account,business,documents,security}','{EU}','https://supabase.com/privacy','active'),
('Vercel','Web application hosting and delivery','{hosting,delivery,security}','{device,network,application,account}','{US,global}','https://vercel.com/legal/privacy-policy','active'),
('Paystack','Payment processing and transaction verification','{payments,fraud_prevention}','{billing,transaction,contact}','{Nigeria,global}','https://paystack.com/privacy','active'),
('Resend','Transactional email delivery','{email,notifications}','{contact,email,transactional}','{US,global}','https://resend.com/legal/privacy-policy','active')
on conflict(provider_name) do update set service_description=excluded.service_description,processing_purposes=excluded.processing_purposes,data_categories=excluded.data_categories,regions=excluded.regions,privacy_url=excluded.privacy_url,status='active';
