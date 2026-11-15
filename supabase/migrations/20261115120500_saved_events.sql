-- saved_events: a user's bookmarked events. Owner-only visibility and writes.
create table public.saved_events (
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  event_id   uuid        not null references public.events(id)   on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, event_id)
);

alter table public.saved_events enable row level security;

create policy "saved_events select self"
  on public.saved_events for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "saved_events insert self"
  on public.saved_events for insert
  to authenticated
  with check (user_id = (select auth.uid()));

create policy "saved_events delete self"
  on public.saved_events for delete
  to authenticated
  using (user_id = (select auth.uid()));
