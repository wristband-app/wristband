-- DF-2a: photos on wristbands (up to 4 per wristband).
--
-- Bucket: PRIVATE `wristband-photos`. A public bucket bypasses RLS on read, so anyone with a path
-- could read a friends-only photo. Reads use the authenticated object endpoint, which evaluates
-- the storage select policy below with the viewer's JWT on every fetch.
-- Path: "<owner-uid>/<wristband-id>_<unix-ms>.jpg" (lowercase, flat folder so account cleanup is
-- one paged list). Objects are immutable: new name per upload, no update policy.
-- Reads go through the table: a photo row is visible exactly when its wristband is (the exists()
-- subquery runs under wristbands RLS: owner / everyone / followers, and not blocked). The storage
-- select policy delegates to the table, so the bucket can never expose a photo the table hides.
-- The owner folder clause only serves upload RETURNING, list and cleanup of unregistered objects.
-- Cleanup of objects is client-side (Supabase rejects SQL DELETE on storage tables); rows cascade
-- from wristbands and profiles. delete_my_account() is unchanged.
-- No functions are created in the storage schema (not allowed from migrations).
--
-- Policy recursion: wristband_photos -> wristbands and storage.objects -> wristband_photos ->
-- wristbands are acyclic. The table's insert check must see storage.objects, whose select policy
-- reads wristband_photos; evaluated under RLS that is a cycle (42P17). So that one check goes
-- through a SECURITY DEFINER helper that reads storage.objects without RLS, limited to the
-- caller's own folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('wristband-photos', 'wristband-photos', false, 1572864, array['image/jpeg'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- ---------- table ------------------------------------------------------------------------

create table public.wristband_photos (
  id           uuid        primary key default gen_random_uuid(),
  wristband_id uuid        not null references public.wristbands(id) on delete cascade,
  owner_id     uuid        not null references public.profiles(id)   on delete cascade,
  path         text        not null unique,
  position     smallint    not null check (position between 0 and 3),
  created_at   timestamptz not null default now(),
  -- 4 slots per wristband and no 5th photo: position is 0..3 and unique, so no trigger is needed.
  constraint wristband_photos_slot_key unique (wristband_id, position),
  constraint wristband_photos_path_shape
    check (path ~ ('^' || owner_id::text || '/' || wristband_id::text || '_[0-9]+\.jpg$'))
);

create index wristband_photos_owner_idx on public.wristband_photos (owner_id);

-- Rows are immutable: editing is delete + insert.
revoke update on public.wristband_photos from anon, authenticated;

alter table public.wristband_photos enable row level security;

create policy "wristband_photos select visible"
  on public.wristband_photos for select
  to authenticated
  using (
    owner_id = (select auth.uid())
    or exists (select 1 from public.wristbands w where w.id = wristband_photos.wristband_id)
  );

-- True when the caller's own folder holds this object. DEFINER only to skip the storage select
-- policy (see recursion note above); reveals nothing about other people's folders.
create or replace function public.wristband_photo_object_exists(object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from storage.objects o
    where o.bucket_id = 'wristband-photos'
      and o.name = object_path
      and (storage.foldername(o.name))[1] = (select auth.uid())::text
  );
$$;

revoke all on function public.wristband_photo_object_exists(text) from public;
revoke execute on function public.wristband_photo_object_exists(text) from anon;
grant execute on function public.wristband_photo_object_exists(text) to authenticated;

-- Upload first, then insert: the helper forces the object to exist, so no row points at nothing.
create policy "wristband_photos insert own"
  on public.wristband_photos for insert
  to authenticated
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.wristbands w
      where w.id = wristband_photos.wristband_id and w.user_id = (select auth.uid()))
    and public.wristband_photo_object_exists(wristband_photos.path)
  );

create policy "wristband_photos delete own"
  on public.wristband_photos for delete
  to authenticated
  using (owner_id = (select auth.uid()));

-- ---------- storage object policies -------------------------------------------------------

create policy "wristband photos select visible" on storage.objects for select to authenticated
  using (
    bucket_id = 'wristband-photos'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or exists (select 1 from public.wristband_photos p where p.path = objects.name)
    )
  );

create policy "wristband photos insert own" on storage.objects for insert to authenticated
  with check (
    bucket_id = 'wristband-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}_[0-9]+\.jpg$'
    and exists (
      select 1 from public.wristbands w
      where w.user_id = (select auth.uid())
        and w.id::text = left(split_part(name, '/', 2), 36))
  );

create policy "wristband photos delete own" on storage.objects for delete to authenticated
  using (
    bucket_id = 'wristband-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ---------- export_my_data: now includes photo paths --------------------------------------
-- Redefined from 20261121140000_export_my_data.sql (unchanged except the new key). Still
-- SECURITY DEFINER with search_path = '' and scoped to auth.uid().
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
      where p.owner_id = v_uid), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.export_my_data() from public;
revoke execute on function public.export_my_data() from anon;
grant execute on function public.export_my_data() to authenticated;
