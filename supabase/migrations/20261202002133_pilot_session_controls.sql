-- The JWT remains cryptographically valid until expiry. Check the underlying
-- Auth session before using it for pilot access, including after logout.
create function pilot_private.has_active_pilot_session()
returns boolean language sql stable security definer set search_path = ''
return exists (
  select 1
  from auth.sessions as session
  join auth.users as player on player.id = session.user_id
  where session.id = case
      when pg_input_is_valid(auth.jwt() ->> 'session_id', 'uuid')
      then (auth.jwt() ->> 'session_id')::uuid
    end
    and session.user_id = auth.uid()
    and (session.not_after is null or session.not_after > now())
    and player.email_confirmed_at is not null
    and not coalesce(player.is_anonymous, false)
    and (auth.jwt() ->> 'is_anonymous') is distinct from 'true'
    and (player.banned_until is null or player.banned_until <= now())
    -- A code-verified recovery session can change its password in Auth.
    -- Discussion access requires an ordinary password sign-in.
    and auth.jwt() -> 'amr' @> '[{"method":"password"}]'::jsonb
);

revoke all on function pilot_private.has_active_pilot_session()
  from public, anon, authenticated, service_role;
grant execute on function pilot_private.has_active_pilot_session() to authenticated;

alter policy "Members see their own invitation" on public.pilot_topic_members
  using (user_id = (select auth.uid()) and (select pilot_private.has_active_pilot_session()));

create function public.pilot_session_active()
returns boolean language sql stable security invoker set search_path = ''
return pilot_private.has_active_pilot_session();

revoke all on function public.pilot_session_active() from public, anon, authenticated, service_role;
grant execute on function public.pilot_session_active() to authenticated;

create or replace function pilot_private.lock_pilot_revision_actor(p_topic_id uuid, require_steward boolean)
returns uuid language plpgsql security invoker set search_path = ''
as $$
declare
  actor uuid := auth.uid();
begin
  if not pilot_private.has_active_pilot_session() or not exists (
    select 1 from public.pilot_topic_members where topic_id = p_topic_id and user_id = actor
      and (not require_steward or role = 'steward')
  ) then
    raise insufficient_privilege using message = 'Topic access required';
  end if;
  perform 1 from public.pilot_topics where id = p_topic_id for no key update;
  perform 1 from public.pilot_topic_members where topic_id = p_topic_id and user_id = actor
    and (not require_steward or role = 'steward') for share;
  if not found or not pilot_private.has_active_pilot_session() then
    raise insufficient_privilege using message = 'Topic access required';
  end if;
  return actor;
end;
$$;

alter function pilot_private.review_pilot_draft(uuid, uuid, integer, uuid, text, text)
  rename to review_pilot_draft_for_member;
revoke all on function pilot_private.review_pilot_draft_for_member(uuid, uuid, integer, uuid, text, text)
  from public, anon, authenticated, service_role;

create function pilot_private.review_pilot_draft(
  p_topic_id uuid, p_draft_id uuid, p_base_version integer,
  p_request_id uuid, p_decision text, p_rationale text
) returns public.pilot_draft_reviews
language plpgsql security definer set search_path = ''
as $$
begin
  perform pilot_private.lock_pilot_revision_actor(p_topic_id, true);
  return pilot_private.review_pilot_draft_for_member(
    p_topic_id, p_draft_id, p_base_version, p_request_id, p_decision, p_rationale
  );
end;
$$;

revoke all on function pilot_private.review_pilot_draft(uuid, uuid, integer, uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function pilot_private.review_pilot_draft(uuid, uuid, integer, uuid, text, text)
  to authenticated;

create or replace function public.review_pilot_draft(
  p_topic_id uuid, p_draft_id uuid, p_base_version integer,
  p_request_id uuid, p_decision text, p_rationale text
) returns public.pilot_draft_reviews
language sql security invoker set search_path = ''
return pilot_private.review_pilot_draft(p_topic_id, p_draft_id, p_base_version, p_request_id, p_decision, p_rationale);
