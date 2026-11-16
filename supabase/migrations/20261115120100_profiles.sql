-- profiles: one row per auth.users row.
-- The handle_new_user trigger that creates these rows is added in migration F1,
-- not here. username is nullable on creation because the user picks it in F1-04.
create table public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  username     citext,
  display_name text,
  avatar_url   text,
  city         text,
  created_at   timestamptz not null default now(),
  constraint profiles_username_format
    check ((username::text) ~ '^[a-z0-9_.]{3,20}$')
);

-- Unique index on the nullable citext column.
-- PostgreSQL treats each NULL as distinct, so multiple null usernames are allowed.
create unique index profiles_username_key on public.profiles (username);

alter table public.profiles enable row level security;

-- Any authenticated user may read all profiles (needed for search, follow flows,
-- and the username-taken check in F1-04).
create policy "profiles select authenticated"
  on public.profiles for select
  to authenticated
  using (true);

-- Only the user may insert their own profile row.
create policy "profiles insert self"
  on public.profiles for insert
  to authenticated
  with check (id = (select auth.uid()));

-- Only the user may update their own profile row.
create policy "profiles update self"
  on public.profiles for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- No DELETE policy: account deletion is handled by a service-role edge function (F10).
