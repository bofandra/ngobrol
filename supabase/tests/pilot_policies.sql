-- Run as postgres after the pilot migration on a disposable local database.
\set ON_ERROR_STOP on
begin;

insert into auth.users (id, email_confirmed_at) values
  ('10000000-0000-4000-8000-000000000001', now()),
  ('10000000-0000-4000-8000-000000000002', now());
insert into auth.sessions (id, user_id) values
  ('11000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001'),
  ('11000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000002');
insert into public.pilot_topics (id, title) values
  ('20000000-0000-4000-8000-000000000001', 'Private'),
  ('20000000-0000-4000-8000-000000000002', 'Shared');
insert into public.pilot_topic_members (topic_id, user_id) values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000002');

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001", "session_id":"11000000-0000-4000-8000-000000000001", "amr":[{"method":"password"}], "is_anonymous":false}';
do $$
declare
  private_topic constant uuid := '20000000-0000-4000-8000-000000000001';
  shared_topic constant uuid := '20000000-0000-4000-8000-000000000002';
  request_id constant uuid := '30000000-0000-4000-8000-000000000001';
  first_id uuid;
begin
  perform public.create_pilot_post(private_topic, request_id, 'Answer', 'Private fixture');
  first_id := (public.create_pilot_post(shared_topic, request_id, 'Question', 'Shared fixture')).id;
  if (public.create_pilot_post(shared_topic, request_id, 'Question', '  Shared fixture ')).id <> first_id then
    raise exception 'Retried post returned a different ID';
  end if;
  begin
    perform public.create_pilot_post(shared_topic, request_id, 'Question', 'Different body');
    raise exception 'Conflicting retry was accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into public.pilot_ai_drafts (topic_id, requested_by, request_id, source_post_ids)
      values (private_topic, (select auth.uid()), request_id, array[first_id]);
    raise exception 'Client was allowed to create an AI draft';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002", "session_id":"11000000-0000-4000-8000-000000000002", "amr":[{"method":"password"}], "is_anonymous":false}';
do $$
begin
  if (select count(*) from public.pilot_topics) <> 1 or
     (select array_agg(body) from public.pilot_posts) is distinct from array['Shared fixture'] then
    raise exception 'B must see the shared topic and its single post';
  end if;
  begin
    perform public.create_pilot_post('20000000-0000-4000-8000-000000000001',
      gen_random_uuid(), 'Answer', 'Cross-topic write');
    raise exception 'B was allowed to post in A''s private topic';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002", "session_id":"11000000-0000-4000-8000-000000000002", "amr":[{"method":"password"}], "is_anonymous":true}';
do $$
begin
  if exists (select from public.pilot_topics) or exists (select from public.pilot_posts) then
    raise exception 'Anonymous Auth sessions must have no access';
  end if;
end;
$$;

set local role anon;
do $$
begin
  begin
    perform 1 from public.pilot_topics;
    raise exception 'The anon role has a topic grant';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local role service_role;
do $$
declare
  topic constant uuid := '20000000-0000-4000-8000-000000000001';
  user_a constant uuid := '10000000-0000-4000-8000-000000000001';
  user_b constant uuid := '10000000-0000-4000-8000-000000000002';
  req constant uuid := '30000000-0000-4000-8000-000000000001';
  source_id uuid := (select id from public.pilot_posts where body = 'Private fixture');
  other_source uuid := (select id from public.pilot_posts where body = 'Shared fixture');
  draft jsonb;
  replay jsonb;
begin
  begin
    perform public.reserve_pilot_ai_draft(topic, user_b, req, array[source_id]);
    raise exception 'Service RPC must still require topic membership';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.reserve_pilot_ai_draft(topic, user_a, req, array[other_source]);
    raise exception 'Cross-topic source sneaked into a draft';
  exception when check_violation then null;
  end;
  draft := public.reserve_pilot_ai_draft(topic, user_a, req, array[source_id]);
  replay := public.reserve_pilot_ai_draft(topic, user_a, req, array[source_id]);
  if draft->>'claimed' <> 'true' or replay->>'claimed' <> 'false' or draft->>'id' <> replay->>'id' then
    raise exception 'Duplicate draft was claimed or returned a different ID';
  end if;
  begin
    perform public.reserve_pilot_ai_draft(topic, user_a, gen_random_uuid(), array[source_id]);
    raise exception 'Cooldown failed';
  exception when sqlstate 'PT429' then null;
  end;
  update public.pilot_ai_drafts set status = 'pending_review', result = '{"draft":{"questions":[]}}'
    where id = (draft->>'id')::uuid;
  replay := public.reserve_pilot_ai_draft(topic, user_a, req, array[source_id]);
  if replay->>'status' <> 'pending_review' or replay->>'claimed' <> 'false' then
    raise exception 'Finished draft did not replay correctly';
  end if;
end;
$$;

reset role;
update auth.sessions set not_after = now() - interval '1 second'
where id = '11000000-0000-4000-8000-000000000002';

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002", "session_id":"11000000-0000-4000-8000-000000000002", "amr":[{"method":"password"}], "is_anonymous":false}';
do $$
begin
  if public.pilot_session_active() or exists (select 1 from public.pilot_topics) then
    raise exception 'An expired session passed the pilot access check';
  end if;
end;
$$;

rollback;
