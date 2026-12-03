create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_display_name text;
  v_avatar_url text;
begin
  v_display_name := coalesce(
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), ''),
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), ''),
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    nullif(trim(split_part(coalesce(new.email, ''), '@', 1)), ''),
    'User'
  );

  v_avatar_url := coalesce(
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'avatar_url', '')), ''),
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'picture', '')), '')
  );

  insert into public.profiles (id, display_name, avatar_url)
  values (new.id, v_display_name, v_avatar_url)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

update public.profiles p
set
  display_name = case
    when nullif(trim(p.display_name), '') is null then coalesce(
      nullif(trim(coalesce(u.raw_user_meta_data ->> 'full_name', '')), ''),
      nullif(trim(coalesce(u.raw_user_meta_data ->> 'name', '')), ''),
      nullif(trim(coalesce(u.raw_user_meta_data ->> 'display_name', '')), ''),
      nullif(trim(split_part(coalesce(u.email, ''), '@', 1)), ''),
      'User'
    )
    else p.display_name
  end,
  avatar_url = case
    when p.avatar_url is null then coalesce(
      nullif(trim(coalesce(u.raw_user_meta_data ->> 'avatar_url', '')), ''),
      nullif(trim(coalesce(u.raw_user_meta_data ->> 'picture', '')), '')
    )
    else p.avatar_url
  end
from auth.users u
where p.id = u.id
  and (
    p.avatar_url is null
    or nullif(trim(p.display_name), '') is null
  );
