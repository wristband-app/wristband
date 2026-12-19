-- Explicit choices for Discover, independent of follows and public profiles.
create table public.genre_preferences (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  genre text not null check (
    char_length(genre) between 1 and 64
    and genre = lower(btrim(genre))
    and genre !~ '[[:cntrl:]]|[[:space:]]{2,}'
  ),
  primary key (user_id, genre)
);

alter table public.genre_preferences enable row level security;
revoke all on public.genre_preferences from public, anon, authenticated;
grant select, insert, delete on public.genre_preferences to authenticated;

create policy "Read own genre choices" on public.genre_preferences
  for select to authenticated using (user_id = (select auth.uid()));
create policy "Add own genre choices" on public.genre_preferences
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "Remove own genre choices" on public.genre_preferences
  for delete to authenticated using (user_id = (select auth.uid()));
