-- Two additions to a wristband, both optional and both safe to ship after the app:
--
-- tie_order: where a show sits among the owner's shows with the same score. Null means "by date".
-- The app compares coalesce(tie_order, starts_at as unix seconds), so settling one tie writes one row.
--
-- wristband_companions: who the owner went with. A private note to self: only the owner can read
-- it, so nobody is told (or shown to others) that they were named.

alter table public.wristbands add column tie_order double precision;
grant update (tie_order) on public.wristbands to authenticated;

create table public.wristband_companions (
  wristband_id uuid        not null references public.wristbands(id) on delete cascade,
  companion_id uuid        not null references public.profiles(id)   on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (wristband_id, companion_id)
);

create index wristband_companions_companion_idx on public.wristband_companions (companion_id);

alter table public.wristband_companions enable row level security;

revoke all on public.wristband_companions from public, anon, authenticated;
grant select, insert, delete on public.wristband_companions to authenticated;

create policy "wristband_companions select own"
  on public.wristband_companions for select
  to authenticated
  using (
    exists (
      select 1 from public.wristbands w
      where w.id = wristband_companions.wristband_id and w.user_id = (select auth.uid()))
    and not public.is_blocked_with(companion_id)
  );

-- Only people you follow can be picked.
create policy "wristband_companions insert own"
  on public.wristband_companions for insert
  to authenticated
  with check (
    exists (
      select 1 from public.wristbands w
      where w.id = wristband_companions.wristband_id and w.user_id = (select auth.uid()))
    and exists (
      select 1 from public.follows f
      where f.follower_id = (select auth.uid()) and f.followee_id = wristband_companions.companion_id)
  );

create policy "wristband_companions delete own"
  on public.wristband_companions for delete
  to authenticated
  using (
    exists (
      select 1 from public.wristbands w
      where w.id = wristband_companions.wristband_id and w.user_id = (select auth.uid()))
  );

-- Download my data includes who you went with.
-- Redefined from 20261222140000_likes_replies.sql; existing keys stay.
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
      from public.wristband_replies r where r.user_id = v_uid), '[]'::jsonb),
    'went_with', coalesce((
      select jsonb_agg(jsonb_build_object(
        'wristband_serial', w.serial, 'username', p.username::text, 'added_at', c.created_at)
        order by w.serial, c.created_at)
      from public.wristband_companions c
      join public.wristbands w on w.id = c.wristband_id
      join public.profiles p on p.id = c.companion_id
      where w.user_id = v_uid), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.export_my_data() from public;
revoke execute on function public.export_my_data() from anon;
grant execute on function public.export_my_data() to authenticated;
