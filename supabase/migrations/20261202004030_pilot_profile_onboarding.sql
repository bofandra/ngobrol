create table public.pilot_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (
    char_length(display_name) between 2 and 32
    and display_name ~ '^[[:alnum:]][[:alnum:] ''-]*[[:alnum:]]$'
    and display_name ~ '[[:alpha:]]'
  ),
  avatar text not null check (avatar in ('wave', 'leaf', 'train')),
  language text not null check (language in ('en', 'id')),
  notice_version text not null check (char_length(notice_version) between 1 and 64),
  acknowledged_at timestamptz not null default now()
);

alter table public.pilot_profiles enable row level security;
revoke all on public.pilot_profiles from public, anon, authenticated, service_role;
grant select on public.pilot_profiles to authenticated;

create policy "Active players read their own profile" on public.pilot_profiles
  for select to authenticated
  using (user_id = (select auth.uid()) and (select pilot_private.has_active_pilot_session()));

create function pilot_private.save_pilot_profile(
  p_display_name text, p_avatar text, p_language text, p_notice_version text
) returns public.pilot_profiles
language plpgsql security definer set search_path = ''
as $$
declare
  player_id uuid := auth.uid();
  clean_name text := btrim(p_display_name);
  saved public.pilot_profiles;
begin
  if not pilot_private.has_active_pilot_session() then
    raise insufficient_privilege using message = 'Active invited session required';
  end if;
  if p_notice_version is distinct from 'pilot-synthetic-v1' then
    raise sqlstate 'PT409' using message = 'pilot_notice_version_changed';
  end if;
  if clean_name is null or char_length(clean_name) not between 2 and 32
    or clean_name !~ '^[[:alnum:]][[:alnum:] ''-]*[[:alnum:]]$'
    or clean_name !~ '[[:alpha:]]'
    or p_avatar is null or p_avatar not in ('wave', 'leaf', 'train')
    or p_language is null or p_language not in ('en', 'id') then
    raise sqlstate 'PT422' using message = 'invalid_pilot_profile';
  end if;

  insert into public.pilot_profiles as profile
    (user_id, display_name, avatar, language, notice_version)
  values (player_id, clean_name, p_avatar, p_language, p_notice_version)
  on conflict (user_id) do update
  set display_name = excluded.display_name,
      avatar = excluded.avatar,
      language = excluded.language,
      notice_version = excluded.notice_version,
      acknowledged_at = case
        when profile.notice_version <> excluded.notice_version then excluded.acknowledged_at
        else profile.acknowledged_at
      end
  returning * into saved;
  return saved;
end;
$$;

revoke all on function pilot_private.save_pilot_profile(text, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function pilot_private.save_pilot_profile(text, text, text, text) to authenticated;

create function public.save_pilot_profile(
  p_display_name text, p_avatar text, p_language text, p_notice_version text
) returns public.pilot_profiles
language sql security invoker set search_path = ''
return pilot_private.save_pilot_profile(p_display_name, p_avatar, p_language, p_notice_version);

revoke all on function public.save_pilot_profile(text, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.save_pilot_profile(text, text, text, text) to authenticated;
