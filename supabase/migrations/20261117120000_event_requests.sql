-- event_requests: user-submitted "please add this show" notes. No SELECT policy
-- for clients — the collaborator's import pipeline uses the service role to read
-- these, mirroring the pattern on public.events.
create table public.event_requests (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  query      text        null,
  status     text        not null default 'pending',
  created_at timestamptz not null default now()
);

-- Supports the collaborator's "newest first" triage query (service role).
create index event_requests_created_at_idx
  on public.event_requests (created_at desc);

alter table public.event_requests enable row level security;

-- Authenticated callers may insert one row per tap, only on their own user_id.
create policy "event_requests insert self"
  on public.event_requests for insert
  to authenticated
  with check (user_id = (select auth.uid()));

-- No SELECT / UPDATE / DELETE policies: clients cannot read, edit or remove
-- requests. The service role (admin tooling + import pipeline) bypasses RLS.
