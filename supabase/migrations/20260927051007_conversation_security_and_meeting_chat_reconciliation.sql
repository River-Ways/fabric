-- Conversation security + production meeting-chat schema reconciliation.
-- Production migration version: 20260927051007.

drop policy if exists "chat_conv_business_all" on public.chat_conversations;
drop policy if exists "chat_msg_business_all" on public.chat_messages;

drop policy if exists "chat_messages_insert_business" on public.chat_messages;
create policy "chat_messages_insert_business"
on public.chat_messages for insert to authenticated
with check (
  business_id = (select get_current_staff.business_id from public.get_current_staff() get_current_staff(id, business_id, role) limit 1)
  and (sender_type <> 'agent' or sender_id = (select get_current_staff.id from public.get_current_staff() get_current_staff(id, business_id, role) limit 1))
  and exists (
    select 1 from public.chat_conversations c
    where c.id = chat_messages.conversation_id and c.business_id = chat_messages.business_id
  )
);

alter table public.meeting_chat_messages
  add column if not exists meeting_id uuid,
  add column if not exists staff_id uuid,
  add column if not exists guest_token text,
  add column if not exists guest_name text,
  add column if not exists body text,
  add column if not exists edited_at timestamptz;

alter table public.meeting_chat_messages alter column meeting_id set not null;
alter table public.meeting_chat_messages alter column body set not null;

do $$
begin
  if not exists (select 1 from pg_constraint where conrelid='public.meeting_chat_messages'::regclass and conname='meeting_chat_messages_meeting_id_fkey') then
    alter table public.meeting_chat_messages add constraint meeting_chat_messages_meeting_id_fkey foreign key (meeting_id) references public.meetings(id) on delete cascade;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.meeting_chat_messages'::regclass and conname='meeting_chat_messages_business_id_fkey') then
    alter table public.meeting_chat_messages add constraint meeting_chat_messages_business_id_fkey foreign key (business_id) references public.businesses(id) on delete cascade;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.meeting_chat_messages'::regclass and conname='meeting_chat_messages_staff_id_fkey') then
    alter table public.meeting_chat_messages add constraint meeting_chat_messages_staff_id_fkey foreign key (staff_id) references public.staff(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.meeting_chat_messages'::regclass and conname='meeting_chat_messages_author_check') then
    alter table public.meeting_chat_messages add constraint meeting_chat_messages_author_check check ((staff_id is not null) or (guest_token is not null));
  end if;
end $$;

create index if not exists idx_meeting_chat_meeting_created on public.meeting_chat_messages(meeting_id, created_at);

alter table public.meeting_chat_messages enable row level security;
alter table public.meeting_chat_messages force row level security;

drop policy if exists "avenize_business_member_access" on public.meeting_chat_messages;
drop policy if exists "meeting_chat_member_access" on public.meeting_chat_messages;
drop policy if exists meeting_chat_select_participant on public.meeting_chat_messages;
drop policy if exists meeting_chat_insert_member on public.meeting_chat_messages;
drop policy if exists meeting_chat_update_own on public.meeting_chat_messages;
drop policy if exists meeting_chat_delete_own on public.meeting_chat_messages;

DROP POLICY IF EXISTS meeting_chat_member_select ON public.meeting_chat_messages;
create policy meeting_chat_member_select on public.meeting_chat_messages for select to authenticated
using (exists (
  select 1 from public.meeting_participants mp join public.staff s on s.id=mp.staff_id
  where mp.meeting_id=meeting_chat_messages.meeting_id and s.user_id=(select auth.uid()) and s.is_active=true
));

DROP POLICY IF EXISTS meeting_chat_member_insert ON public.meeting_chat_messages;
create policy meeting_chat_member_insert on public.meeting_chat_messages for insert to authenticated
with check (
  staff_id=(select s.id from public.staff s where s.user_id=(select auth.uid()) and s.is_active=true limit 1)
  and exists (
    select 1 from public.meeting_participants mp join public.staff s on s.id=mp.staff_id
    where mp.meeting_id=meeting_chat_messages.meeting_id and s.user_id=(select auth.uid()) and s.is_active=true
  )
  and exists (
    select 1 from public.meetings m where m.id=meeting_chat_messages.meeting_id and m.business_id=meeting_chat_messages.business_id
  )
);

DROP POLICY IF EXISTS meeting_chat_member_update ON public.meeting_chat_messages;
create policy meeting_chat_member_update on public.meeting_chat_messages for update to authenticated
using (staff_id=(select s.id from public.staff s where s.user_id=(select auth.uid()) and s.is_active=true limit 1))
with check (staff_id=(select s.id from public.staff s where s.user_id=(select auth.uid()) and s.is_active=true limit 1));

DROP POLICY IF EXISTS meeting_chat_member_delete ON public.meeting_chat_messages;
create policy meeting_chat_member_delete on public.meeting_chat_messages for delete to authenticated
using (staff_id=(select s.id from public.staff s where s.user_id=(select auth.uid()) and s.is_active=true limit 1));
