-- follows: one-directional follow graph (follower_id → followee_id).
-- The social graph is intentionally public to authenticated users; follower/following
-- counts and the wristbands friends-visibility subquery (F7) depend on it.
create table public.follows (
  follower_id uuid        not null references public.profiles(id) on delete cascade,
  followee_id uuid        not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (follower_id, followee_id),
  constraint follows_no_self check (follower_id <> followee_id)
);

-- The PK already covers (follower_id, followee_id).
-- Additional index on followee_id supports follower-count queries.
create index follows_followee_idx on public.follows (followee_id);

alter table public.follows enable row level security;

-- Any authenticated user may read all follows rows.
create policy "follows select authenticated"
  on public.follows for select
  to authenticated
  using (true);

-- A user may only create follows where they are the follower.
create policy "follows insert self"
  on public.follows for insert
  to authenticated
  with check (follower_id = (select auth.uid()));

-- A user may only delete their own follows.
create policy "follows delete self"
  on public.follows for delete
  to authenticated
  using (follower_id = (select auth.uid()));
