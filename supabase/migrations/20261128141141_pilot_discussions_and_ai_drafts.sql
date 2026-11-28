create table public.pilot_topics (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 1 and 150),
  created_at timestamptz not null default now()
);

create table public.pilot_topic_members (
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (topic_id, user_id)
);
create index pilot_topic_members_user_idx on public.pilot_topic_members (user_id, topic_id);

create table public.pilot_posts (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  author_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  request_id uuid not null,
  kind text not null check (kind in ('Question', 'Answer', 'Suggestion')),
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  unique (topic_id, author_id, request_id)
);
create index pilot_posts_topic_time_idx on public.pilot_posts (topic_id, created_at desc, id desc);
create index pilot_posts_author_idx on public.pilot_posts (author_id);

create table public.pilot_ai_drafts (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  source_post_ids uuid[] not null check (cardinality(source_post_ids) between 1 and 6),
  status text not null default 'generating' check (status in ('generating', 'pending_review', 'failed')),
  result jsonb,
  created_at timestamptz not null default now(),
  unique (topic_id, requested_by, request_id),
  check ((status = 'pending_review') = (result is not null))
);
create index pilot_ai_drafts_topic_time_idx on public.pilot_ai_drafts (topic_id, created_at desc, id desc);
create index pilot_ai_drafts_requester_idx on public.pilot_ai_drafts (requested_by);

alter table public.pilot_topics enable row level security;
alter table public.pilot_topic_members enable row level security;
alter table public.pilot_posts enable row level security;
alter table public.pilot_ai_drafts enable row level security;

revoke all on public.pilot_topics, public.pilot_topic_members, public.pilot_posts, public.pilot_ai_drafts
  from public, anon, authenticated;
grant select on public.pilot_topics, public.pilot_topic_members, public.pilot_posts, public.pilot_ai_drafts
  to authenticated;
grant insert (topic_id, request_id, kind, body) on public.pilot_posts to authenticated;
grant select, insert, update, delete on public.pilot_topics, public.pilot_topic_members,
  public.pilot_posts, public.pilot_ai_drafts to service_role;

create policy "Members see their own invitation" on public.pilot_topic_members
  for select to authenticated using (
    user_id = (select auth.uid()) and ((select auth.jwt()) ->> 'is_anonymous') is distinct from 'true'
  );

create policy "Members read their topics" on public.pilot_topics
  for select to authenticated using (id in (select topic_id from public.pilot_topic_members));

create policy "Members read posts in their topics" on public.pilot_posts
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));

create policy "Members contribute as themselves" on public.pilot_posts
  for insert to authenticated with check (
    author_id = (select auth.uid()) and topic_id in (select topic_id from public.pilot_topic_members)
  );

create policy "Members read drafts in their topics" on public.pilot_ai_drafts
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));

create function public.create_pilot_post(p_topic_id uuid, p_request_id uuid, p_kind text, p_body text)
returns public.pilot_posts
language plpgsql security invoker set search_path = ''
as $$
declare
  post public.pilot_posts;
begin
  insert into public.pilot_posts (topic_id, request_id, kind, body)
  values (p_topic_id, p_request_id, p_kind, btrim(p_body))
  on conflict (topic_id, author_id, request_id) do nothing
  returning * into post;

  if not found then
    select * into strict post from public.pilot_posts
    where topic_id = p_topic_id and author_id = (select auth.uid()) and request_id = p_request_id;
    if post.kind is distinct from p_kind or post.body is distinct from btrim(p_body) then
      raise unique_violation using message = 'Request ID already used for a different post';
    end if;
  end if;
  return post;
end;
$$;
revoke all on function public.create_pilot_post(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.create_pilot_post(uuid, uuid, text, text) to authenticated;

create function public.reserve_pilot_ai_draft(
  p_topic_id uuid, p_user_id uuid, p_request_id uuid, p_source_ids uuid[]
) returns jsonb
language plpgsql security invoker set search_path = ''
as $$
declare
  draft public.pilot_ai_drafts;
begin
  -- Serialize reservations for this membership so parallel requests cannot skip the cooldown.
  perform 1 from public.pilot_topic_members
    where topic_id = p_topic_id and user_id = p_user_id for update;
  if not found then
    raise insufficient_privilege using message = 'Topic membership required';
  end if;

  select * into draft from public.pilot_ai_drafts
    where topic_id = p_topic_id and requested_by = p_user_id and request_id = p_request_id;
  if found then
    if draft.source_post_ids is distinct from p_source_ids then
      raise unique_violation using message = 'Request ID already used with different sources';
    end if;
    if draft.status = 'generating' and draft.created_at < now() - interval '120 seconds' then
      update public.pilot_ai_drafts set status = 'failed'
        where id = draft.id and status = 'generating';
      select * into strict draft from public.pilot_ai_drafts where id = draft.id;
    end if;
    return jsonb_build_object('id', draft.id, 'status', draft.status, 'claimed', false);
  end if;

  if p_source_ids is null or cardinality(p_source_ids) not between 1 and 6 or (
    select count(*) from public.pilot_posts where topic_id = p_topic_id and id = any(p_source_ids)
  ) <> cardinality(p_source_ids) then
    raise check_violation using message = 'All sources must be distinct posts in this topic';
  end if;

  if exists (select 1 from public.pilot_ai_drafts
    where topic_id = p_topic_id and requested_by = p_user_id and created_at > now() - interval '60 seconds') then
    raise sqlstate 'PT429' using message = 'Wait before requesting another draft for this topic';
  end if;

  insert into public.pilot_ai_drafts (topic_id, requested_by, request_id, source_post_ids)
    values (p_topic_id, p_user_id, p_request_id, p_source_ids) returning * into draft;
  return jsonb_build_object('id', draft.id, 'status', draft.status, 'claimed', true);
end;
$$;
revoke all on function public.reserve_pilot_ai_draft(uuid, uuid, uuid, uuid[])
  from public, anon, authenticated;
grant execute on function public.reserve_pilot_ai_draft(uuid, uuid, uuid, uuid[]) to service_role;
