alter table public.pilot_topics
  add column context text not null default '' check (char_length(context) <= 2000),
  add column visibility text not null default 'private' check (visibility = 'private'),
  add column owner_id uuid,
  add column created_by uuid references auth.users(id),
  add column creation_request_id uuid,
  add constraint pilot_topics_creation_actor_request_key unique (created_by, creation_request_id),
  add constraint pilot_topics_creation_metadata_check check (
    (created_by is null and creation_request_id is null)
    or (created_by is not null and creation_request_id is not null and owner_id is not null)
  ),
  add constraint pilot_topics_owner_membership_fk
    foreign key (id, owner_id) references public.pilot_topic_members(topic_id, user_id)
    deferrable initially deferred;

-- Topic ownership is unset for legacy operator-provisioned topics. Their
-- memberships and their visibility under RLS carry forward as before.

create function pilot_private.create_pilot_topic(
  p_request_id uuid, p_title text, p_context text, p_visibility text
) returns public.pilot_topics
language plpgsql security definer set search_path = ''
as $$
declare
  player_id uuid := auth.uid();
  clean_title text := regexp_replace(p_title, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  clean_context text := regexp_replace(coalesce(p_context, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g');
  topic public.pilot_topics;
begin
  if not pilot_private.has_active_pilot_session() then
    raise insufficient_privilege using message = 'Active invited session required';
  end if;
  if not exists (
    select 1 from public.pilot_profiles
    where user_id = player_id and notice_version = 'pilot-synthetic-v1'
  ) then
    raise insufficient_privilege using message = 'Current pilot acknowledgement required';
  end if;
  if p_visibility is distinct from 'private' then
    raise sqlstate 'PT422' using message = 'private_topics_only';
  end if;
  if p_request_id is null or clean_title is null or char_length(clean_title) not between 10 and 120
      or char_length(clean_context) > 2000 then
    raise sqlstate 'PT422' using message = 'invalid_pilot_topic';
  end if;

  insert into public.pilot_topics
    (title, context, visibility, owner_id, created_by, creation_request_id)
  values (clean_title, clean_context, p_visibility, player_id, player_id, p_request_id)
  on conflict on constraint pilot_topics_creation_actor_request_key do nothing
  returning * into topic;

  if found then
    insert into public.pilot_topic_members (topic_id, user_id, role)
    values (topic.id, player_id, 'steward');
    return topic;
  end if;

  select * into topic from public.pilot_topics
    where created_by = player_id and creation_request_id = p_request_id;
  if not found or not exists (
    select 1 from public.pilot_topic_members
    where topic_id = topic.id and user_id = player_id
  ) then
    raise insufficient_privilege using message = 'Topic access required';
  end if;
  if topic.title is distinct from clean_title or topic.context is distinct from clean_context then
    raise sqlstate 'PT409' using message = 'topic_creation_request_conflict';
  end if;
  return topic;
end;
$$;

revoke all on function pilot_private.create_pilot_topic(uuid, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function pilot_private.create_pilot_topic(uuid, text, text, text) to authenticated;

create function public.create_pilot_topic(
  p_request_id uuid, p_title text, p_context text, p_visibility text
) returns public.pilot_topics
language sql security invoker set search_path = ''
return pilot_private.create_pilot_topic(p_request_id, p_title, p_context, p_visibility);

revoke all on function public.create_pilot_topic(uuid, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.create_pilot_topic(uuid, text, text, text) to authenticated;
