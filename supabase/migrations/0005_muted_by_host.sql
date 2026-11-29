alter table public.meeting_participants
  add column if not exists muted_by_host_at timestamptz;

create or replace function public.host_mute_participant(p_meeting_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_meeting_host(p_meeting_id) then
    raise exception 'NOT_HOST';
  end if;

  update public.meeting_participants mp
  set is_muted = true,
      muted_by_host_at = now()
  where mp.meeting_id = p_meeting_id
    and mp.user_id = p_user_id
    and mp.user_id <> auth.uid()
    and mp.status = 'admitted'
    and mp.left_at is null;
end;
$$;

grant execute on function public.host_mute_participant(uuid, uuid) to authenticated;

revoke update on table public.meeting_participants from authenticated;
grant update (is_muted, is_camera_off, hand_raised, last_seen_at)
  on table public.meeting_participants
  to authenticated;

drop policy if exists "participants_update_own" on public.meeting_participants;

create policy "participants_update_own"
  on public.meeting_participants
  for update
  to authenticated
  using (user_id = auth.uid() and status = 'admitted')
  with check (user_id = auth.uid() and status = 'admitted');
