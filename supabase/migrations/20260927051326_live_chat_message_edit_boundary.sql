-- Live Chat message edit boundary.
-- Production migration version: 20260927051326.

drop policy if exists chat_messages_update_business on public.chat_messages;
DROP POLICY IF EXISTS chat_messages_update_own_or_manager ON public.chat_messages;
create policy chat_messages_update_own_or_manager
on public.chat_messages
for update to authenticated
using (
  business_id = (select g.business_id from public.get_current_staff() g limit 1)
  and (
    sender_id = (select g.id from public.get_current_staff() g limit 1)
    or (select g.role from public.get_current_staff() g limit 1) in ('owner','admin','manager')
  )
)
with check (
  business_id = (select g.business_id from public.get_current_staff() g limit 1)
  and (
    sender_id = (select g.id from public.get_current_staff() g limit 1)
    or (select g.role from public.get_current_staff() g limit 1) in ('owner','admin','manager')
  )
);
