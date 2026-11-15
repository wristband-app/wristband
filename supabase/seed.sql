-- Seed: 10 fictional live-event rows for local development and F2 Search screen.
-- All artist and venue names are invented; none are real trademarks.
-- Dates span 2025–2027 to give a mix of past and future events.
-- Idempotent: on conflict (source, source_id) do nothing, so running db reset
-- a second time (or applying against an existing dev DB) does not duplicate rows.
insert into public.events (name, venue_name, venue_city, starts_at, source, source_id)
values
  ('Crimson Echo',       'Meridian Hall',    'Chicago',   '2025-04-05 02:00:00+00', 'seed', 'seed-001'),
  ('The Drift',          'Lakeview Bowl',    'Austin',    '2025-07-18 03:00:00+00', 'seed', 'seed-002'),
  ('Paper Wolves',       'Foundry Stage',    'Detroit',   '2025-10-31 23:30:00+00', 'seed', 'seed-003'),
  ('Velvet Machine',     'Silver Pavilion',  'Seattle',   '2026-01-25 02:30:00+00', 'seed', 'seed-004'),
  ('Harbour Bell',       'East Pier',        'Halifax',   '2026-05-10 23:00:00+00', 'seed', 'seed-005'),
  ('Neon Undertow',      'Arcade Rooms',     'Calgary',   '2026-09-06 02:00:00+00', 'seed', 'seed-006'),
  ('Lantern Parade',     'The Orchard',      'Montreal',  '2026-11-28 02:30:00+00', 'seed', 'seed-007'),
  ('Cassette Futures',   'Paper Theatre',    'Vancouver', '2027-02-14 03:00:00+00', 'seed', 'seed-008'),
  ('Hollow Choir',       'Ivory Rooms',      'Ottawa',    '2027-06-21 02:00:00+00', 'seed', 'seed-009'),
  ('Lowtide Carnival',   'Beacon Yard',      'Victoria',  '2027-09-27 02:30:00+00', 'seed', 'seed-010')
on conflict (source, source_id) do nothing;
