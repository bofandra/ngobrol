alter table public.pilot_topic_members
  add column role text not null default 'member' check (role in ('member', 'steward'));

alter table public.pilot_ai_drafts add unique (topic_id, id);

create table public.pilot_draft_reviews (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  draft_id uuid not null,
  reviewer_id uuid not null references auth.users(id),
  request_id uuid not null,
  decision text not null check (decision in ('accept', 'reject', 'request_revision')),
  rationale text not null check (char_length(rationale) between 1 and 2000 and rationale ~ '[^[:space:]]'),
  base_version integer not null check (base_version >= 0),
  created_at timestamptz not null default now(),
  unique (topic_id, id),
  unique (topic_id, draft_id),
  unique (topic_id, reviewer_id, request_id),
  foreign key (topic_id, draft_id) references public.pilot_ai_drafts (topic_id, id)
    deferrable initially deferred
);
create index pilot_draft_reviews_reviewer_idx on public.pilot_draft_reviews (reviewer_id);

create table public.pilot_graph_versions (
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  version integer not null check (version > 0),
  parent_version integer generated always as (nullif(version - 1, 0)) stored,
  review_id uuid not null,
  factors jsonb not null check (jsonb_typeof(factors) = 'array' and jsonb_array_length(factors) > 0),
  links jsonb not null check (jsonb_typeof(links) = 'array'),
  primary key (topic_id, version),
  unique (topic_id, review_id),
  foreign key (topic_id, review_id) references public.pilot_draft_reviews (topic_id, id)
    deferrable initially deferred,
  foreign key (topic_id, parent_version) references public.pilot_graph_versions (topic_id, version)
    deferrable initially deferred
);

alter table public.pilot_draft_reviews enable row level security;
alter table public.pilot_graph_versions enable row level security;
revoke all on public.pilot_draft_reviews, public.pilot_graph_versions
  from public, anon, authenticated, service_role;
grant select on public.pilot_draft_reviews, public.pilot_graph_versions to authenticated, service_role;

create policy "Members read reviews in their topics" on public.pilot_draft_reviews
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));
create policy "Members read versions in their topics" on public.pilot_graph_versions
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));

create schema if not exists pilot_private;
revoke all on schema pilot_private from public, anon, authenticated, service_role;
grant usage on schema pilot_private to authenticated;

create function pilot_private.protect_pilot_ai_draft() returns trigger
language plpgsql security invoker set search_path = ''
as $$
begin
  if old.status <> 'generating' or new.status not in ('pending_review', 'failed') or
    (to_jsonb(new) - 'status' - 'result') is distinct from
    (to_jsonb(old) - 'status' - 'result') then
    raise check_violation using message = 'Only a generating draft can be finalized';
  end if;
  return new;
end;
$$;
revoke all on function pilot_private.protect_pilot_ai_draft() from public, anon, authenticated, service_role;
create trigger protect_pilot_ai_draft before update on public.pilot_ai_drafts
  for each row execute function pilot_private.protect_pilot_ai_draft();

create function pilot_private.valid_draft_text(value jsonb, max_length integer) returns boolean
language sql immutable security invoker set search_path = ''
return coalesce(jsonb_typeof(value) = 'string' and
  char_length(btrim(value #>> '{}')) between 1 and max_length, false);
revoke all on function pilot_private.valid_draft_text(jsonb, integer) from public, anon, authenticated, service_role;

create function pilot_private.valid_draft_sources(item jsonb, allowed uuid[]) returns boolean
language sql immutable security invoker set search_path = ''
return case when jsonb_typeof(item -> 'source_post_ids') = 'array' then (
  select count(*) between 1 and 6 and count(distinct value) = count(*) and
    bool_and(coalesce(value = any(allowed::text[]), false))
  from jsonb_array_elements_text(item -> 'source_post_ids')
) else false end;
revoke all on function pilot_private.valid_draft_sources(jsonb, uuid[]) from public, anon, authenticated, service_role;

create function pilot_private.review_pilot_draft(
  p_topic_id uuid, p_draft_id uuid, p_base_version integer,
  p_request_id uuid, p_decision text, p_rationale text
) returns public.pilot_draft_reviews
language plpgsql security definer set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  clean_rationale text := regexp_replace(p_rationale, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  draft public.pilot_ai_drafts;
  review public.pilot_draft_reviews;
  current_graph public.pilot_graph_versions;
  current_version integer;
  draft_graph jsonb;
  new_factors jsonb;
  new_links jsonb;
begin
  -- Acquire the topic lock only for stewards. Recheck under a membership lock
  -- to serialize with role changes while avoiding locks for unauthorized users.
  if actor is null or (auth.jwt() ->> 'is_anonymous') = 'true' or not exists (
    select 1 from public.pilot_topic_members
    where topic_id = p_topic_id and user_id = actor and role = 'steward'
  ) then
    raise insufficient_privilege using message = 'Topic steward access required';
  end if;
  perform 1 from public.pilot_topics where id = p_topic_id for no key update;
  perform 1 from public.pilot_topic_members
    where topic_id = p_topic_id and user_id = actor and role = 'steward' for share;
  if not found then
    raise insufficient_privilege using message = 'Topic steward access required';
  end if;

  select * into review from public.pilot_draft_reviews
    where topic_id = p_topic_id and reviewer_id = actor and request_id = p_request_id;
  if found then
    if review.draft_id is distinct from p_draft_id or
      review.base_version is distinct from p_base_version or
      review.decision is distinct from p_decision or
      review.rationale is distinct from clean_rationale then
      raise sqlstate 'PT409' using message = 'review_request_conflict';
    end if;
    return review;
  end if;

  if p_request_id is null or p_base_version is null or p_base_version < 0 or
    p_decision is null or p_decision not in ('accept', 'reject', 'request_revision') or
    clean_rationale is null or char_length(clean_rationale) not between 1 and 2000 then
    raise sqlstate 'PT422' using message = 'invalid_review';
  end if;
  select * into current_graph from public.pilot_graph_versions
    where topic_id = p_topic_id order by version desc limit 1;
  current_version := coalesce(current_graph.version, 0);
  if current_version <> p_base_version then
    raise sqlstate 'PT409' using message = 'stale_graph_version';
  end if;

  select * into draft from public.pilot_ai_drafts
    where topic_id = p_topic_id and id = p_draft_id and status = 'pending_review' for share;
  if not found then
    raise sqlstate 'PT422' using message = 'draft_unavailable';
  end if;
  if exists (select 1 from public.pilot_draft_reviews where topic_id = p_topic_id and draft_id = p_draft_id) then
    raise sqlstate 'PT409' using message = 'draft_already_reviewed';
  end if;

  if p_decision = 'accept' then
    -- Keep every originally selected post in the same topic through commit.
    perform 1 from public.pilot_posts
      where topic_id = p_topic_id and id = any(draft.source_post_ids)
      order by id for share;
    if (select count(*) from public.pilot_posts
      where topic_id = p_topic_id and id = any(draft.source_post_ids)) <> cardinality(draft.source_post_ids) then
      raise sqlstate 'PT422' using message = 'draft_sources_unavailable';
    end if;

    draft_graph := draft.result -> 'draft';
    if jsonb_typeof(draft_graph -> 'factors') is distinct from 'array' or
      jsonb_typeof(draft_graph -> 'links') is distinct from 'array' or
      jsonb_typeof(draft_graph -> 'questions') is distinct from 'array' or
      not pilot_private.valid_draft_text(draft.result -> 'model', 350) or
      not pilot_private.valid_draft_text(draft.result -> 'model_revision', 350) or
      not pilot_private.valid_draft_text(draft.result -> 'prompt_version', 350) then
      raise sqlstate 'PT422' using message = 'invalid_draft_graph';
    end if;
    if jsonb_array_length(draft_graph -> 'factors') not between 1 and 5 or
      jsonb_array_length(draft_graph -> 'links') > 4 or
      jsonb_array_length(draft_graph -> 'questions') > 3 then
      raise sqlstate 'PT422' using message = 'invalid_draft_graph';
    end if;
    if exists (
      select 1 from jsonb_array_elements(draft_graph -> 'factors') as f
      where not pilot_private.valid_draft_text(f -> 'label', 100)
        or f ->> 'label' <> btrim(f ->> 'label')
        or not pilot_private.valid_draft_text(f -> 'definition', 350)
        or not pilot_private.valid_draft_sources(f, draft.source_post_ids)
    ) or exists (
      select 1 from jsonb_array_elements(draft_graph -> 'questions') as q
      where not pilot_private.valid_draft_text(q -> 'question', 350)
        or not pilot_private.valid_draft_sources(q, draft.source_post_ids)
    ) then
      raise sqlstate 'PT422' using message = 'invalid_draft_graph';
    end if;

    -- Model v1 identifies endpoints by exact local labels. Resolve them only
    -- inside this draft and assign stable IDs from the draft ID and ordinal.
    select jsonb_agg(f || jsonb_build_object(
      'id', draft.id::text || ':factor:' || pos,
      'draft_id', draft.id
    ) order by pos) into new_factors
    from jsonb_array_elements(draft_graph -> 'factors') with ordinality as factor(f, pos);

    if exists (
      select 1 from jsonb_array_elements(coalesce(current_graph.factors, '[]') || new_factors) as f
      group by lower(regexp_replace(btrim(f ->> 'label'), '[[:space:]]+', ' ', 'g'))
      having count(*) > 1
    ) then
      raise sqlstate 'PT422' using message = 'factor_label_conflict';
    end if;

    if exists (
      select 1 from jsonb_array_elements(draft_graph -> 'links') as l
      where not pilot_private.valid_draft_text(l -> 'source', 100)
        or not pilot_private.valid_draft_text(l -> 'target', 100)
        or l ->> 'source' = l ->> 'target'
        or coalesce(l ->> 'polarity', '') not in ('+', '-')
        or not pilot_private.valid_draft_text(l -> 'rationale', 350)
        or not pilot_private.valid_draft_text(l -> 'uncertainty', 350)
        or not pilot_private.valid_draft_sources(l, draft.source_post_ids)
        or not exists (select 1 from jsonb_array_elements(new_factors) as f where f ->> 'label' = l ->> 'source')
        or not exists (select 1 from jsonb_array_elements(new_factors) as f where f ->> 'label' = l ->> 'target')
    ) or exists (
      select 1 from jsonb_array_elements(draft_graph -> 'links') as l
      group by l ->> 'source', l ->> 'target' having count(*) > 1
    ) then
      raise sqlstate 'PT422' using message = 'invalid_draft_graph';
    end if;
    select coalesce(jsonb_agg((l - 'source' - 'target') || jsonb_build_object(
      'id', draft.id::text || ':link:' || pos, 'draft_id', draft.id,
      'source_id', source_factor ->> 'id', 'target_id', target_factor ->> 'id'
    ) order by pos), '[]') into new_links
    from jsonb_array_elements(draft_graph -> 'links') with ordinality as link(l, pos)
    join jsonb_array_elements(new_factors) as source_factor on source_factor ->> 'label' = l ->> 'source'
    join jsonb_array_elements(new_factors) as target_factor on target_factor ->> 'label' = l ->> 'target';
  end if;

  insert into public.pilot_draft_reviews
    (topic_id, draft_id, reviewer_id, request_id, decision, rationale, base_version)
  values (p_topic_id, p_draft_id, actor, p_request_id, p_decision, clean_rationale, p_base_version)
  returning * into review;

  if p_decision = 'accept' then
    insert into public.pilot_graph_versions (topic_id, version, review_id, factors, links)
    values (p_topic_id, p_base_version + 1, review.id,
      coalesce(current_graph.factors, '[]') || new_factors,
      coalesce(current_graph.links, '[]') || new_links);
  end if;
  return review;
end;
$$;
revoke all on function pilot_private.review_pilot_draft(uuid, uuid, integer, uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function pilot_private.review_pilot_draft(uuid, uuid, integer, uuid, text, text) to authenticated;

create function public.review_pilot_draft(
  p_topic_id uuid, p_draft_id uuid, p_base_version integer,
  p_request_id uuid, p_decision text, p_rationale text
) returns public.pilot_draft_reviews
language sql security invoker set search_path = ''
return pilot_private.review_pilot_draft(p_topic_id, p_draft_id, p_base_version, p_request_id, p_decision, p_rationale);
revoke all on function public.review_pilot_draft(uuid, uuid, integer, uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.review_pilot_draft(uuid, uuid, integer, uuid, text, text) to authenticated;

create function public.read_pilot_graph_review(p_topic_id uuid, p_draft_ids uuid[]) returns jsonb
language sql stable security invoker set search_path = ''
return (
  select jsonb_build_object(
    'role', member.role,
    'reviews', coalesce((
      select jsonb_agg(to_jsonb(review)) from public.pilot_draft_reviews as review
      where review.topic_id = p_topic_id and review.draft_id = any(p_draft_ids)
    ), '[]'),
    'graph', (
      select to_jsonb(graph) || jsonb_build_object('review', to_jsonb(review))
      from public.pilot_graph_versions as graph
      join public.pilot_draft_reviews as review on review.topic_id = graph.topic_id and review.id = graph.review_id
      where graph.topic_id = p_topic_id order by graph.version desc limit 1
    )
  )
  from public.pilot_topic_members as member where member.topic_id = p_topic_id
);
revoke all on function public.read_pilot_graph_review(uuid, uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.read_pilot_graph_review(uuid, uuid[]) to authenticated;
