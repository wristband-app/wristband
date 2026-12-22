-- Likes and one-level replies on wristbands the viewer can already see.
-- Replies do not nest. A reply is visible exactly when its wristband is.

create table public.wristband_likes (
  user_id      uuid not null references public.profiles(id) on delete cascade,
  wristband_id uuid not null references public.wristbands(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (user_id, wristband_id)
);

create index wristband_likes_wristband_idx on public.wristband_likes (wristband_id);

alter table public.wristband_likes enable row level security;

revoke all on public.wristband_likes from public, anon, authenticated;
grant select, insert, delete on public.wristband_likes to authenticated;

create policy "wristband_likes select visible"
  on public.wristband_likes for select
  to authenticated
  using (
    exists (select 1 from public.wristbands w where w.id = wristband_likes.wristband_id)
    and not public.is_blocked_with(user_id)
  );

create policy "wristband_likes insert own"
  on public.wristband_likes for insert
  to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.wristbands w where w.id = wristband_id)
  );

create policy "wristband_likes delete own"
  on public.wristband_likes for delete
  to authenticated
  using (user_id = (select auth.uid()));

create table public.wristband_replies (
  id           uuid primary key default gen_random_uuid(),
  wristband_id uuid not null references public.wristbands(id) on delete cascade,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  body         text not null check (char_length(btrim(body)) between 1 and 500),
  created_at   timestamptz not null default now()
);

create index wristband_replies_wristband_idx
  on public.wristband_replies (wristband_id, created_at);

alter table public.wristband_replies enable row level security;

revoke all on public.wristband_replies from public, anon, authenticated;
grant select, insert, delete on public.wristband_replies to authenticated;

create policy "wristband_replies select visible"
  on public.wristband_replies for select
  to authenticated
  using (
    exists (select 1 from public.wristbands w where w.id = wristband_replies.wristband_id)
    and not public.is_blocked_with(user_id)
  );

create policy "wristband_replies insert own"
  on public.wristband_replies for insert
  to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.wristbands w where w.id = wristband_id)
  );

create policy "wristband_replies delete own"
  on public.wristband_replies for delete
  to authenticated
  using (user_id = (select auth.uid()));

-- Download my data includes the caller's likes and replies.
-- Redefined from 20261201120000_explore_data.sql; existing keys stay.
create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'export_my_data: not signed in' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'exported_at', now(),
    'format', 'wristband-export-v1',
    'account', (
      select jsonb_build_object('user_id', u.id, 'email', u.email, 'created_at', u.created_at)
      from auth.users u where u.id = v_uid),
    'profile', (
      select jsonb_build_object(
        'username', p.username::text, 'display_name', p.display_name, 'city', p.city,
        'avatar_path', p.avatar_url, 'created_at', p.created_at)
      from public.profiles p where p.id = v_uid),
    'wristbands', coalesce((
      select jsonb_agg(jsonb_build_object(
        'serial', w.serial, 'event', e.name, 'venue', e.venue_name, 'city', e.venue_city,
        'date', e.starts_at, 'score', w.score, 'note', w.note, 'visibility', w.visibility,
        'logged_at', w.created_at) order by w.serial)
      from public.wristbands w join public.events e on e.id = w.event_id
      where w.user_id = v_uid), '[]'::jsonb),
    'saved_events', coalesce((
      select jsonb_agg(jsonb_build_object(
        'event', e.name, 'venue', e.venue_name, 'date', e.starts_at, 'saved_at', s.created_at)
        order by s.created_at)
      from public.saved_events s join public.events e on e.id = s.event_id
      where s.user_id = v_uid), '[]'::jsonb),
    'favourite_artists', coalesce((
      select jsonb_agg(f.artist_name order by f.created_at)
      from public.favourite_artists f where f.user_id = v_uid), '[]'::jsonb),
    'following', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', f.created_at)
        order by f.created_at)
      from public.follows f join public.profiles p on p.id = f.followee_id
      where f.follower_id = v_uid), '[]'::jsonb),
    'followers', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', f.created_at)
        order by f.created_at)
      from public.follows f join public.profiles p on p.id = f.follower_id
      where f.followee_id = v_uid), '[]'::jsonb),
    'blocked_accounts', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', b.created_at)
        order by b.created_at)
      from public.blocks b join public.profiles p on p.id = b.blocked_id
      where b.blocker_id = v_uid), '[]'::jsonb),
    'reports_filed', coalesce((
      select jsonb_agg(jsonb_build_object('reason', r.reason, 'details', r.details,
        'status', r.status, 'filed_at', r.created_at) order by r.created_at)
      from public.reports r where r.reporter_id = v_uid), '[]'::jsonb),
    'show_requests', coalesce((
      select jsonb_agg(jsonb_build_object('query', q.query, 'status', q.status,
        'requested_at', q.created_at) order by q.created_at)
      from public.event_requests q where q.user_id = v_uid), '[]'::jsonb),
    'push_devices', coalesce((
      select count(*) from public.push_tokens t where t.user_id = v_uid), 0),
    'wristband_photos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'wristband_serial', w.serial, 'position', p.position, 'path', p.path,
        'added_at', p.created_at) order by w.serial, p.position)
      from public.wristband_photos p join public.wristbands w on w.id = p.wristband_id
      where p.owner_id = v_uid), '[]'::jsonb),
    'event_rsvps', coalesce((
      select jsonb_agg(jsonb_build_object(
        'event', e.name, 'venue', e.venue_name, 'date', e.starts_at, 'status', r.status,
        'since', r.created_at) order by r.created_at)
      from public.event_rsvps r join public.events e on e.id = r.event_id
      where r.user_id = v_uid), '[]'::jsonb),
    'likes', coalesce((
      select jsonb_agg(jsonb_build_object('wristband_id', l.wristband_id, 'liked_at', l.created_at)
        order by l.created_at)
      from public.wristband_likes l where l.user_id = v_uid), '[]'::jsonb),
    'replies', coalesce((
      select jsonb_agg(jsonb_build_object(
        'wristband_id', r.wristband_id, 'body', r.body, 'replied_at', r.created_at)
        order by r.created_at)
      from public.wristband_replies r where r.user_id = v_uid), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.export_my_data() from public;
revoke execute on function public.export_my_data() from anon;
grant execute on function public.export_my_data() to authenticated;
