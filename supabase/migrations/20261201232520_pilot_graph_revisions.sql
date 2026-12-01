create table public.pilot_graph_revisions (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  author_id uuid not null references auth.users(id),
  request_id uuid not null,
  base_version integer not null check (base_version > 0),
  kind text not null,
  operations jsonb,
  target_version integer,
  rationale text not null check (char_length(rationale) between 1 and 2000),
  source_post_ids uuid[] not null check (cardinality(source_post_ids) between 1 and 6),
  created_at timestamptz not null default now(),
  unique (topic_id, id),
  unique (topic_id, author_id, request_id),
  check ((kind = 'edit' and operations is not null and target_version is null) or
    (kind = 'reverse' and operations is null and target_version is not null and target_version < base_version)),
  foreign key (topic_id, base_version) references public.pilot_graph_versions (topic_id, version)
    deferrable initially deferred,
  foreign key (topic_id, target_version) references public.pilot_graph_versions (topic_id, version)
    deferrable initially deferred
);

create table public.pilot_revision_reviews (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.pilot_topics(id) on delete cascade,
  proposal_id uuid not null,
  reviewer_id uuid not null references auth.users(id),
  request_id uuid not null,
  base_version integer not null check (base_version > 0),
  decision text not null check (decision in ('accept', 'reject', 'request_revision')),
  rationale text not null check (char_length(rationale) between 1 and 2000),
  created_at timestamptz not null default now(),
  published_version integer generated always as (case when decision = 'accept' then base_version + 1 end) stored,
  unique (topic_id, id),
  unique (topic_id, proposal_id),
  unique (topic_id, reviewer_id, request_id),
  foreign key (topic_id, proposal_id) references public.pilot_graph_revisions (topic_id, id)
    deferrable initially deferred
);

alter table public.pilot_graph_versions
  alter column review_id drop not null,
  add column revision_review_id uuid,
  add check (num_nonnulls(review_id, revision_review_id) = 1),
  add unique (topic_id, revision_review_id),
  add foreign key (topic_id, revision_review_id) references public.pilot_revision_reviews (topic_id, id)
    deferrable initially deferred;

create index pilot_graph_revisions_author_idx on public.pilot_graph_revisions (author_id);
create index pilot_graph_revisions_base_idx on public.pilot_graph_revisions (topic_id, base_version);
create index pilot_graph_revisions_target_idx on public.pilot_graph_revisions (topic_id, target_version);
create index pilot_graph_revisions_page_idx on public.pilot_graph_revisions (topic_id, created_at desc, id desc);
create index pilot_revision_reviews_reviewer_idx on public.pilot_revision_reviews (reviewer_id);

alter table public.pilot_graph_revisions enable row level security;
alter table public.pilot_revision_reviews enable row level security;
revoke all on public.pilot_graph_revisions, public.pilot_revision_reviews
  from public, anon, authenticated, service_role;
grant select on public.pilot_graph_revisions, public.pilot_revision_reviews to authenticated;
create policy "Members read revisions in their topics" on public.pilot_graph_revisions
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));
create policy "Members read revision reviews in their topics" on public.pilot_revision_reviews
  for select to authenticated using (topic_id in (select topic_id from public.pilot_topic_members));

create function pilot_private.lock_pilot_revision_actor(p_topic_id uuid, require_steward boolean)
returns uuid language plpgsql security invoker set search_path = ''
as $$
declare
  actor uuid := auth.uid();
begin
  if actor is null or (auth.jwt() ->> 'is_anonymous') = 'true' or not exists (
    select 1 from public.pilot_topic_members where topic_id = p_topic_id and user_id = actor
      and (not require_steward or role = 'steward')
  ) then
    raise insufficient_privilege using message = 'Topic access required';
  end if;
  -- Same row and lock order as review_pilot_draft.
  perform 1 from public.pilot_topics where id = p_topic_id for no key update;
  perform 1 from public.pilot_topic_members where topic_id = p_topic_id and user_id = actor
    and (not require_steward or role = 'steward') for share;
  if not found then
    raise insufficient_privilege using message = 'Topic access required';
  end if;
  return actor;
end;
$$;

create function pilot_private.check_pilot_revision_sources(p_topic_id uuid, sources uuid[])
returns void language plpgsql security invoker set search_path = ''
as $$
begin
  if coalesce(cardinality(sources), 0) not between 1 and 6 then
    raise sqlstate 'PT422' using message = 'revision_sources_unavailable';
  end if;
  perform 1 from public.pilot_posts where topic_id = p_topic_id and id = any(sources)
    order by id for share;
  if (select count(*) from public.pilot_posts where topic_id = p_topic_id and id = any(sources))
    <> cardinality(sources) then
    raise sqlstate 'PT422' using message = 'revision_sources_unavailable';
  end if;
end;
$$;

create function pilot_private.preview_pilot_revision(
  base public.pilot_graph_versions, kind text, operations jsonb, target_version integer
) returns public.pilot_graph_versions
language plpgsql security invoker set search_path = ''
as $$
declare
  preview public.pilot_graph_versions := base;
  op jsonb;
  action text;
  item_id text;
  factor_op boolean;
  touched text[] := array[]::text[];
  allowed text[];
  fields jsonb;
  changes jsonb;
  items jsonb;
begin
  if kind = 'reverse' and operations is null and target_version between 1 and base.version - 1 then
    select * into preview from public.pilot_graph_versions
      where topic_id = base.topic_id and version = target_version;
    if not found then
      raise sqlstate 'PT422' using message = 'invalid_reversal_target';
    end if;
  elsif kind = 'edit' and target_version is null and jsonb_typeof(operations) = 'array' then
    if jsonb_array_length(operations) not between 1 and 20 then
      raise sqlstate 'PT422' using message = 'invalid_revision_size';
    end if;
    for op in select value from jsonb_array_elements(operations)
    loop
      action := op ->> 'op';
      item_id := op ->> 'id';
      allowed := case action
        when 'update_factor' then array['label', 'definition']
        when 'update_link' then array['polarity', 'rationale', 'uncertainty']
        when 'remove_factor' then array[]::text[]
        when 'remove_link' then array[]::text[]
      end;
      if jsonb_typeof(op) <> 'object' or allowed is null or
         not pilot_private.valid_draft_text(op -> 'id', 100) then
        raise sqlstate 'PT422' using message = 'invalid_revision_operation';
      end if;
      factor_op := action in ('update_factor', 'remove_factor');
      fields := op - 'op' - 'id';
      if item_id = any(touched) or fields - allowed <> '{}' or
        (action in ('update_factor', 'update_link') and fields = '{}') then
        raise sqlstate 'PT422' using message = 'invalid_revision_operation';
      end if;
      touched := array_append(touched, item_id);
      if exists (
        select 1 from jsonb_each(fields) as field(key, value)
        where jsonb_typeof(value) <> 'string' or case key
          when 'polarity' then value #>> '{}' not in ('+', '-')
          else char_length(regexp_replace(value #>> '{}', '^[[:space:]]+|[[:space:]]+$', '', 'g'))
            not between 1 and (case key when 'label' then 100 else 350 end)
        end
      ) then
        raise sqlstate 'PT422' using message = 'invalid_revision_field';
      end if;
      select coalesce(jsonb_object_agg(key,
        regexp_replace(value, '^[[:space:]]+|[[:space:]]+$', '', 'g')), '{}')
        into changes from jsonb_each_text(fields);

      items := case when factor_op then preview.factors else preview.links end;
      if not exists (select 1 from jsonb_array_elements(items) as i where i ->> 'id' = item_id) then
        raise sqlstate 'PT422' using message = 'unknown_revision_target';
      end if;
      select coalesce(jsonb_agg(case when i ->> 'id' = item_id then i || changes else i end
        order by pos), '[]') into items
        from jsonb_array_elements(items) with ordinality as item(i, pos)
        where action in ('update_factor', 'update_link') or i ->> 'id' <> item_id;
      if factor_op then
        preview.factors := items;
      else
        preview.links := items;
      end if;
    end loop;

    if jsonb_array_length(preview.factors) = 0 then
      raise sqlstate 'PT422' using message = 'empty_graph';
    end if;
    if exists (
      select 1 from jsonb_array_elements(preview.factors) as f
      group by lower(regexp_replace(btrim(f ->> 'label'), '[[:space:]]+', ' ', 'g'))
      having count(*) > 1
    ) then
      raise sqlstate 'PT422' using message = 'factor_label_conflict';
    end if;
    if exists (
      select 1 from jsonb_array_elements(preview.links) as l
      where not exists (select 1 from jsonb_array_elements(preview.factors) as f where f ->> 'id' = l ->> 'source_id')
         or not exists (select 1 from jsonb_array_elements(preview.factors) as f where f ->> 'id' = l ->> 'target_id')
    ) then
      raise sqlstate 'PT422' using message = 'incident_links_require_removal';
    end if;
  else
    raise sqlstate 'PT422' using message = 'invalid_revision_payload';
  end if;

  if preview.factors = base.factors and preview.links = base.links then
    raise sqlstate 'PT422' using message = 'empty_revision';
  end if;
  return preview;
end;
$$;

create function pilot_private.create_pilot_revision(
  p_topic_id uuid, p_request_id uuid, p_base_version integer, p_kind text,
  p_operations jsonb, p_target_version integer, p_rationale text, p_source_post_ids uuid[]
) returns public.pilot_graph_revisions language plpgsql security definer set search_path = ''
as $$
declare
  actor uuid := pilot_private.lock_pilot_revision_actor(p_topic_id, false);
  clean_rationale text := regexp_replace(p_rationale, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  proposal public.pilot_graph_revisions;
  base public.pilot_graph_versions;
begin
  select * into proposal from public.pilot_graph_revisions
    where topic_id = p_topic_id and author_id = actor and request_id = p_request_id;
  if found then
    if (proposal.base_version, proposal.kind, proposal.operations, proposal.target_version,
        proposal.rationale, proposal.source_post_ids) is distinct from
       (p_base_version, p_kind, p_operations, p_target_version, clean_rationale, p_source_post_ids) then
      raise sqlstate 'PT409' using message = 'revision_request_conflict';
    end if;
    return proposal;
  end if;

  if p_request_id is null or p_base_version is null or p_base_version < 1 or
    clean_rationale is null or char_length(clean_rationale) not between 1 and 2000 then
    raise sqlstate 'PT422' using message = 'invalid_revision';
  end if;
  select * into base from public.pilot_graph_versions
    where topic_id = p_topic_id order by version desc limit 1;
  if base.version is distinct from p_base_version then
    raise sqlstate 'PT409' using message = 'stale_graph_version';
  end if;

  perform pilot_private.check_pilot_revision_sources(p_topic_id, p_source_post_ids);
  perform pilot_private.preview_pilot_revision(base, p_kind, p_operations, p_target_version);
  insert into public.pilot_graph_revisions
    (topic_id, author_id, request_id, base_version, kind, operations, target_version, rationale, source_post_ids)
  values (p_topic_id, actor, p_request_id, p_base_version, p_kind, p_operations,
    p_target_version, clean_rationale, p_source_post_ids)
  returning * into proposal;
  return proposal;
end;
$$;

create function pilot_private.review_pilot_revision(
  p_topic_id uuid, p_proposal_id uuid, p_request_id uuid, p_base_version integer,
  p_decision text, p_rationale text
) returns public.pilot_revision_reviews language plpgsql security definer set search_path = ''
as $$
declare
  actor uuid := pilot_private.lock_pilot_revision_actor(p_topic_id, true);
  clean_rationale text := regexp_replace(p_rationale, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  proposal public.pilot_graph_revisions;
  review public.pilot_revision_reviews;
  base public.pilot_graph_versions;
  preview public.pilot_graph_versions;
begin
  select * into review from public.pilot_revision_reviews
    where topic_id = p_topic_id and reviewer_id = actor and request_id = p_request_id;
  if found then
    if (review.proposal_id, review.base_version, review.decision, review.rationale) is distinct from
       (p_proposal_id, p_base_version, p_decision, clean_rationale) then
      raise sqlstate 'PT409' using message = 'review_request_conflict';
    end if;
    return review;
  end if;

  if p_request_id is null or p_base_version is null or p_base_version < 1 or
    p_decision is null or p_decision not in ('accept', 'reject', 'request_revision') or
    clean_rationale is null or char_length(clean_rationale) not between 1 and 2000 then
    raise sqlstate 'PT422' using message = 'invalid_review';
  end if;
  select * into proposal from public.pilot_graph_revisions
    where topic_id = p_topic_id and id = p_proposal_id;
  if not found then
    raise sqlstate 'PT422' using message = 'revision_unavailable';
  end if;
  if exists (select 1 from public.pilot_revision_reviews where topic_id = p_topic_id and proposal_id = p_proposal_id) then
    raise sqlstate 'PT409' using message = 'revision_already_reviewed';
  end if;
  select * into base from public.pilot_graph_versions
    where topic_id = p_topic_id order by version desc limit 1;
  if base.version is distinct from p_base_version or proposal.base_version <> p_base_version then
    raise sqlstate 'PT409' using message = 'stale_graph_version';
  end if;

  if p_decision = 'accept' then
    perform pilot_private.check_pilot_revision_sources(p_topic_id, proposal.source_post_ids);
    preview := pilot_private.preview_pilot_revision(base, proposal.kind, proposal.operations, proposal.target_version);
  end if;
  insert into public.pilot_revision_reviews
    (topic_id, proposal_id, reviewer_id, request_id, base_version, decision, rationale)
  values (p_topic_id, proposal.id, actor, p_request_id, p_base_version, p_decision, clean_rationale)
  returning * into review;

  if review.published_version is not null then
    insert into public.pilot_graph_versions (topic_id, version, revision_review_id, factors, links)
    values (p_topic_id, review.published_version, review.id, preview.factors, preview.links);
  end if;
  return review;
end;
$$;

create function public.create_pilot_revision(
  p_topic_id uuid, p_request_id uuid, p_base_version integer, p_kind text,
  p_operations jsonb, p_target_version integer, p_rationale text, p_source_post_ids uuid[]
) returns public.pilot_graph_revisions language sql security invoker set search_path = ''
return pilot_private.create_pilot_revision(
  p_topic_id, p_request_id, p_base_version, p_kind, p_operations, p_target_version, p_rationale, p_source_post_ids
);

create function public.review_pilot_revision(
  p_topic_id uuid, p_proposal_id uuid, p_request_id uuid, p_base_version integer,
  p_decision text, p_rationale text
) returns public.pilot_revision_reviews language sql security invoker set search_path = ''
return pilot_private.review_pilot_revision(p_topic_id, p_proposal_id, p_request_id, p_base_version, p_decision, p_rationale);

create function public.read_pilot_revisions(p_topic_id uuid, p_before uuid default null)
returns setof jsonb language sql stable security invoker set search_path = ''
as $$
  select to_jsonb(proposal) || jsonb_build_object('review', to_jsonb(review))
  from public.pilot_graph_revisions as proposal
  left join public.pilot_revision_reviews as review
    on review.topic_id = proposal.topic_id and review.proposal_id = proposal.id
  where proposal.topic_id = p_topic_id and (p_before is null or
    (proposal.created_at, proposal.id) < (
      select cursor_row.created_at, cursor_row.id from public.pilot_graph_revisions as cursor_row
        where cursor_row.topic_id = p_topic_id and cursor_row.id = p_before
    ))
  order by proposal.created_at desc, proposal.id desc limit 20;
$$;

create function pilot_private.pilot_graph_payload(graph public.pilot_graph_versions)
returns jsonb language sql stable security invoker set search_path = ''
return to_jsonb(graph) || case when graph.review_id is not null then jsonb_build_object(
  'origin', 'ai', 'review', (select to_jsonb(review) from public.pilot_draft_reviews as review
    where review.topic_id = graph.topic_id and review.id = graph.review_id)
) else jsonb_build_object(
  'origin', 'human', 'revision', (
    select to_jsonb(proposal) || jsonb_build_object('review', to_jsonb(review))
    from public.pilot_revision_reviews as review
    join public.pilot_graph_revisions as proposal
      on proposal.topic_id = review.topic_id and proposal.id = review.proposal_id
    where review.topic_id = graph.topic_id and review.id = graph.revision_review_id
  )
) end;

create function public.read_pilot_graph_version(p_topic_id uuid, p_version integer)
returns jsonb language sql stable security invoker set search_path = ''
return (
  select pilot_private.pilot_graph_payload(graph)
  from public.pilot_graph_versions as graph where graph.topic_id = p_topic_id and graph.version = p_version
);

create or replace function public.read_pilot_graph_review(p_topic_id uuid, p_draft_ids uuid[]) returns jsonb
language sql stable security invoker set search_path = ''
return (
  select jsonb_build_object(
    'role', member.role,
    'supports_revisions', true,
    'reviews', coalesce((
      select jsonb_agg(to_jsonb(review)) from public.pilot_draft_reviews as review
      where review.topic_id = p_topic_id and review.draft_id = any(p_draft_ids)
    ), '[]'),
    'graph', (
      select pilot_private.pilot_graph_payload(graph) from public.pilot_graph_versions as graph
      where graph.topic_id = p_topic_id order by graph.version desc limit 1
    )
  )
  from public.pilot_topic_members as member where member.topic_id = p_topic_id
);

revoke all on function
  pilot_private.lock_pilot_revision_actor(uuid, boolean),
  pilot_private.check_pilot_revision_sources(uuid, uuid[]),
  pilot_private.preview_pilot_revision(public.pilot_graph_versions, text, jsonb, integer),
  pilot_private.create_pilot_revision(uuid, uuid, integer, text, jsonb, integer, text, uuid[]),
  pilot_private.review_pilot_revision(uuid, uuid, uuid, integer, text, text),
  pilot_private.pilot_graph_payload(public.pilot_graph_versions),
  public.create_pilot_revision(uuid, uuid, integer, text, jsonb, integer, text, uuid[]),
  public.review_pilot_revision(uuid, uuid, uuid, integer, text, text),
  public.read_pilot_revisions(uuid, uuid),
  public.read_pilot_graph_version(uuid, integer)
from public, anon, authenticated, service_role;

grant execute on function
  pilot_private.create_pilot_revision(uuid, uuid, integer, text, jsonb, integer, text, uuid[]),
  pilot_private.review_pilot_revision(uuid, uuid, uuid, integer, text, text),
  pilot_private.pilot_graph_payload(public.pilot_graph_versions),
  public.create_pilot_revision(uuid, uuid, integer, text, jsonb, integer, text, uuid[]),
  public.review_pilot_revision(uuid, uuid, uuid, integer, text, text),
  public.read_pilot_revisions(uuid, uuid),
  public.read_pilot_graph_version(uuid, integer)
to authenticated;
