alter table public.chat_messages
  alter column id set default gen_random_uuid();

drop policy if exists "chat_insert_member" on public.chat_messages;
create policy "chat_insert_member"
  on public.chat_messages
  for insert
  to authenticated
  with check (
    id is not null
    and user_id = auth.uid()
    and public.is_meeting_member(meeting_id)
  );

grant select, insert, delete on table public.chat_messages to authenticated;
