-- F9-02a: profile photos.
-- Public bucket, not signed URLs: profiles (and so avatar_url) are readable by every signed-in
-- user and avatars render in lists, where expiring per-image URLs would defeat caching. Public
-- reads bypass RLS, so there is no read policy for display; "select own" below only serves
-- list/RETURNING/delete.
-- avatar_url stores the object path "<uid>/<unix-ms>.jpg", never a URL. The check constraint
-- pins it to the row's own folder, so a client cannot point other devices at another host.
-- Account deletion cleanup is client-side (Storage API): Supabase rejects direct SQL DELETE on
-- storage tables and a SQL delete would orphan the file. delete_my_account() is unchanged.
-- No functions are created in the storage schema (not allowed from migrations).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/jpeg'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy "avatars select own" on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "avatars insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
              and name ~ '^[^/]+/[0-9]+\.jpg$');

create policy "avatars update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
              and name ~ '^[^/]+/[0-9]+\.jpg$');

create policy "avatars delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

alter table public.profiles
  add constraint profiles_avatar_url_own_object
    check (avatar_url is null or avatar_url ~ ('^' || id::text || '/[0-9]+\.jpg$')),
  add constraint profiles_display_name_shape
    check (display_name is null
           or (char_length(display_name) between 1 and 40
               and display_name !~ '^[[:space:]]|[[:space:]]$'
               and display_name !~ '[[:cntrl:]]'));

comment on column public.profiles.avatar_url is
  'Object path in the public avatars bucket: <id>/<unix-ms>.jpg. Not a URL; the app builds the public URL.';
