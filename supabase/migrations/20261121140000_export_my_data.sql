-- export_my_data: Settings → Download my data (right of access under PIPEDA / GDPR-style laws).
-- Returns everything Wristband stores about the caller as one JSON document. SECURITY DEFINER
-- only to read the caller's own sign-in email from auth.users; every other query is scoped to
-- auth.uid(). Other people's private data is never included (followers are listed by username
-- only, as anyone signed in can already see).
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
      select count(*) from public.push_tokens t where t.user_id = v_uid), 0)
  );
end;
$$;

revoke all on function public.export_my_data() from public;
revoke execute on function public.export_my_data() from anon;
grant execute on function public.export_my_data() to authenticated;
