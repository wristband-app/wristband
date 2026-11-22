-- Real events: the `import-events` edge function fills public.events from Ticketmaster
-- (upcoming shows) and MusicBrainz (past shows). Additive only.
--
-- source_url: the event's page at its source. Ticketmaster's API terms ask apps to link back,
-- and it lets the app offer "Tickets" for upcoming shows. Seed rows keep null.
alter table public.events
  add column if not exists source_url text
    check (source_url is null or source_url ~ '^https://');

-- import_runs: when each search / city import last ran, so repeated searches for the same thing
-- don't hit the APIs again within a day (Ticketmaster allows 5,000 calls/day, MusicBrainz 1/sec).
-- Written and read only by the edge function (service role, which bypasses RLS).
create table public.event_import_runs (
  run_key     text        primary key,
  ran_at      timestamptz not null default now(),
  imported    int         not null default 0
);

revoke all on public.event_import_runs from anon, authenticated;
alter table public.event_import_runs enable row level security;

-- Clients never touch this table; the explicit deny keeps the RLS guard's "at least one policy"
-- rule and documents intent.
create policy "event_import_runs no client access"
  on public.event_import_runs for select
  to authenticated
  using (false);
