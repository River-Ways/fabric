-- Lifecycle trigger functions are internal implementation details, not SQL APIs.
revoke all on function public.sync_business_event_source() from public, anon, authenticated;
revoke all on function public.sync_attendance_event_instance() from public, anon, authenticated;
revoke all on function public.sync_field_visit_event_instance() from public, anon, authenticated;
revoke all on function public.guard_attendance_checkout() from public, anon, authenticated;

-- Lifecycle data used by the Action Center is business-scoped and realtime-readable.
do $$
begin
  begin alter publication supabase_realtime add table public.business_event_instances; exception when duplicate_object then null; when undefined_object then null; end;
  begin alter publication supabase_realtime add table public.business_event_transitions; exception when duplicate_object then null; when undefined_object then null; end;
  begin alter publication supabase_realtime add table public.business_event_bindings; exception when duplicate_object then null; when undefined_object then null; end;
  begin alter publication supabase_realtime add table public.attendance_breaks; exception when duplicate_object then null; when undefined_object then null; end;
end $$;

notify pgrst,'reload schema';
