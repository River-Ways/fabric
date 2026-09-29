-- Remove exact duplicate public RLS policies identified by the Supabase security advisor.
-- These are byte-for-byte equivalent predicates/roles/commands; the older canonical
-- policy is retained in every case. No distinct access path is removed.

drop policy if exists "assets_select_same_business" on public.assets;
drop policy if exists "Custom domains view" on public.custom_domains;
drop policy if exists "escalation_viewable" on public.escalation_rules;
drop policy if exists "incidents_viewable" on public.incidents;
drop policy if exists "Users can manage own preferences" on public.notification_preferences;
