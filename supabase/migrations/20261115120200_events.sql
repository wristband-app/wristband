-- events: concert/live-event rows imported from external sources or seeded.
-- Clients cannot write to this table (no INSERT/UPDATE/DELETE policies); the
-- service role and import pipelines use the service key, which bypasses RLS.
create table public.events (
  id         uuid        primary key default gen_random_uuid(),
  name       text        not null,
  venue_name text        not null,
  venue_city text,
  starts_at  timestamptz not null,
  -- Generated column: UTC calendar year of starts_at.
  -- extract(year from timestamptz) is NOT immutable on PG17, so we first convert
  -- to a plain timestamp via "at time zone 'UTC'" (immutable because the zone is a
  -- literal string), then extract from the resulting timestamp (also immutable).
  year       int generated always as (
               extract(year from (starts_at at time zone 'UTC'))::int
             ) stored,
  source     text        not null,
  source_id  text        not null,
  created_at timestamptz not null default now(),
  constraint events_source_source_id_key unique (source, source_id)
);

-- Supports the "recent events" sort in F2 Search.
create index events_starts_at_idx on public.events (starts_at desc);

-- Supports trigram similarity search over event names in F2 Search.
create index events_name_trgm_idx
  on public.events using gin (name gin_trgm_ops);

alter table public.events enable row level security;

-- Any authenticated user may read all events.
create policy "events select authenticated"
  on public.events for select
  to authenticated
  using (true);

-- No INSERT/UPDATE/DELETE policies: clients cannot modify events rows.
