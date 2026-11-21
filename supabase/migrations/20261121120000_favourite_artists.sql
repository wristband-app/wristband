-- favourite_artists: the artists a user picked in onboarding (F9-03). Owner-only visibility and writes.
-- artist_name is free text with no FK, so the events collaborator can later map it to a real
-- artists table. No UPDATE policy (rename = delete + insert) and no anon policy.
create table public.favourite_artists (
  user_id     uuid        not null references public.profiles(id) on delete cascade,
  artist_name text        not null,
  created_at  timestamptz not null default now(),
  primary key (user_id, artist_name),
  constraint favourite_artists_name_shape check (
    artist_name = btrim(artist_name)
    and char_length(artist_name) between 1 and 100
    and artist_name !~ '[[:cntrl:]]'
  )
);

alter table public.favourite_artists enable row level security;

create policy "favourite_artists select self"
  on public.favourite_artists for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "favourite_artists insert self"
  on public.favourite_artists for insert
  to authenticated
  with check (user_id = (select auth.uid()));

create policy "favourite_artists delete self"
  on public.favourite_artists for delete
  to authenticated
  using (user_id = (select auth.uid()));
