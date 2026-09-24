create or replace function public.attendance_max_session_hours()
returns integer
language sql
immutable
set search_path=''
as $$ select 24 $$;
revoke all on function public.attendance_max_session_hours() from public, anon;
grant execute on function public.attendance_max_session_hours() to authenticated;
