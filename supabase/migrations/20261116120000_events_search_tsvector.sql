-- Additive only: adds a generated tsvector column and GIN index on public.events.
-- Does NOT touch source, source_id, the unique index, events_starts_at_idx,
-- events_name_trgm_idx, or any RLS policy. Safe to push to a hosted project
-- that already carries the F0-07 events table.
-- After this PR merges, run `supabase db push` to apply to the hosted project.
alter table public.events
  add column search tsvector generated always as (
    to_tsvector(
      'english',
      coalesce(name, '') || ' ' || coalesce(venue_name, '')
    )
  ) stored;

create index events_search_idx
  on public.events using gin (search);
