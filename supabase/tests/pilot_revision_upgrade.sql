-- Run against the disposable stack at migration 20261128235454.
\set ON_ERROR_STOP on
begin;

insert into auth.users (id) values ('10000000-0000-4000-8000-000000000011');
insert into public.pilot_topics (id, title)
values ('20000000-0000-4000-8000-000000000011', 'Synthetic upgrade fixture');
insert into public.pilot_topic_members (topic_id, user_id, role) values (
  '20000000-0000-4000-8000-000000000011', '10000000-0000-4000-8000-000000000011', 'steward'
);
insert into public.pilot_posts (id, topic_id, author_id, request_id, kind, body) values (
  '30000000-0000-4000-8000-000000000011', '20000000-0000-4000-8000-000000000011',
  '10000000-0000-4000-8000-000000000011', gen_random_uuid(), 'Answer', 'Synthetic source'
);
insert into public.pilot_ai_drafts
  (id, topic_id, requested_by, request_id, source_post_ids, status, result)
values (
  '40000000-0000-4000-8000-000000000011', '20000000-0000-4000-8000-000000000011',
  '10000000-0000-4000-8000-000000000011', gen_random_uuid(),
  array['30000000-0000-4000-8000-000000000011'::uuid], 'pending_review',
  '{"model":"Fixture","model_revision":"1","prompt_version":"1","draft":{
    "factors":[{"label":"Traffic","definition":"Vehicles per hour",
    "source_post_ids":["30000000-0000-4000-8000-000000000011"]}],
    "links":[],"questions":[]}}'::jsonb
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000011","is_anonymous":false}';
select (public.review_pilot_draft(
  '20000000-0000-4000-8000-000000000011', '40000000-0000-4000-8000-000000000011', 0,
  gen_random_uuid(), 'accept', 'Synthetic review'
)).id;
reset role;
set constraints all immediate;

create temporary table original_graph as
  select topic_id, version, parent_version, review_id, factors, links
  from public.pilot_graph_versions
  where topic_id = '20000000-0000-4000-8000-000000000011';

\ir ../migrations/20261201232520_pilot_graph_revisions.sql

do $$
begin
  if not exists (
    select 1 from original_graph as old
    join public.pilot_graph_versions as graph using (topic_id, version)
    where graph.review_id = old.review_id and graph.parent_version is not distinct from old.parent_version
      and graph.factors = old.factors and graph.links = old.links and graph.revision_review_id is null
  ) then
    raise exception 'Upgrade did not preserve the legacy AI graph, review and sources';
  end if;
end;
$$;

set local role authenticated;
do $$
declare
  graph jsonb := public.read_pilot_graph_version('20000000-0000-4000-8000-000000000011', 1);
begin
  if graph ->> 'origin' is distinct from 'ai' or
    graph #>> '{review,draft_id}' is distinct from '40000000-0000-4000-8000-000000000011' then
    raise exception 'Upgraded AI history no longer loads';
  end if;
end;
$$;

rollback;
