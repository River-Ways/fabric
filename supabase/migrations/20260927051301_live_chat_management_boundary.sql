-- Live Chat management boundary.
-- Production migration version: 20260927051301.

drop policy if exists chat_conversations_update_business on public.chat_conversations;
DROP POLICY IF EXISTS chat_conversations_update_manager ON public.chat_conversations;
create policy chat_conversations_update_manager
on public.chat_conversations
for update to authenticated
using (
  business_id = (select g.business_id from public.get_current_staff() g limit 1)
  and (select g.role from public.get_current_staff() g limit 1) in ('owner','admin','manager')
)
with check (
  business_id = (select g.business_id from public.get_current_staff() g limit 1)
  and (select g.role from public.get_current_staff() g limit 1) in ('owner','admin','manager')
);

create or replace function public.mark_chat_conversation_read(p_conversation_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_business_id uuid;
begin
  select business_id into v_business_id
  from public.chat_conversations
  where id = p_conversation_id;

  if v_business_id is null then return false; end if;

  if not exists (
    select 1 from public.staff s
    where s.user_id = (select auth.uid())
      and s.business_id = v_business_id
      and s.is_active = true
  ) then return false; end if;

  update public.chat_conversations
  set unread_count = 0
  where id = p_conversation_id and business_id = v_business_id;

  return found;
end;
$$;

revoke all on function public.mark_chat_conversation_read(uuid) from public, anon;
grant execute on function public.mark_chat_conversation_read(uuid) to authenticated;
