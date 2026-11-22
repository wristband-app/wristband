-- Seed: 30 fictional live-event rows for local development and F2 Search screen.
-- All artist and venue names are invented; none are real trademarks.
-- Dates span 2025–2027 to give a mix of past and future events.
-- Idempotent: on conflict (source, source_id) do nothing, so running db reset
-- a second time (or applying against an existing dev DB) does not duplicate rows.
-- Shared tokens (venue names and name fragments) appear across multiple rows so
-- ordering and limit behaviour is testable. "Crimson" appears in several rows as
-- the probe term for rls_guard.sql (F2-01); update that file in lockstep if the
-- probe term changes.
insert into public.events (name, venue_name, venue_city, starts_at, source, source_id)
values
  ('Crimson Echo',         'Meridian Hall',    'Chicago',     '2025-04-05 02:00:00+00', 'seed', 'seed-001'),
  ('The Drift',            'Lakeview Bowl',    'Austin',      '2025-07-18 03:00:00+00', 'seed', 'seed-002'),
  ('Paper Wolves',         'Foundry Stage',    'Detroit',     '2025-10-31 23:30:00+00', 'seed', 'seed-003'),
  ('Velvet Machine',       'Silver Pavilion',  'Seattle',     '2026-01-25 02:30:00+00', 'seed', 'seed-004'),
  ('Harbour Bell',         'East Pier',        'Halifax',     '2026-05-10 23:00:00+00', 'seed', 'seed-005'),
  ('Neon Undertow',        'Arcade Rooms',     'Calgary',     '2026-09-06 02:00:00+00', 'seed', 'seed-006'),
  ('Lantern Parade',       'The Orchard',      'Montreal',    '2026-11-28 02:30:00+00', 'seed', 'seed-007'),
  ('Cassette Futures',     'Paper Theatre',    'Vancouver',   '2027-02-14 03:00:00+00', 'seed', 'seed-008'),
  ('Hollow Choir',         'Ivory Rooms',      'Ottawa',      '2027-06-21 02:00:00+00', 'seed', 'seed-009'),
  ('Lowtide Carnival',     'Beacon Yard',      'Victoria',    '2027-09-27 02:30:00+00', 'seed', 'seed-010'),
  ('Crimson Circuit',      'Coliseum West',    'Denver',      '2025-03-14 03:00:00+00', 'seed', 'seed-011'),
  ('Velvet Shore',         'Silver Pavilion',  'Portland',    '2025-05-22 02:00:00+00', 'seed', 'seed-012'),
  ('Midnight Bloom',       'Foundry Stage',    'Cleveland',   '2025-08-10 03:00:00+00', 'seed', 'seed-013'),
  ('Solar Wraith',         'Beacon Yard',      'Regina',      '2025-11-15 03:00:00+00', 'seed', 'seed-014'),
  ('Iron Pastoral',        'The Orchard',      'Saskatoon',   '2026-02-28 02:00:00+00', 'seed', 'seed-015'),
  ('Phantom Reel',         'Arcade Rooms',     'Winnipeg',    '2026-04-19 02:30:00+00', 'seed', 'seed-016'),
  ('Glass Ladder',         'Meridian Hall',    'Chicago',     '2026-07-04 03:00:00+00', 'seed', 'seed-017'),
  ('Ember Circuit',        'East Pier',        'Halifax',     '2026-08-23 02:00:00+00', 'seed', 'seed-018'),
  ('Stone Quill',          'Lakeview Bowl',    'Nashville',   '2026-10-11 02:30:00+00', 'seed', 'seed-019'),
  ('Wire Pastoral',        'Ivory Rooms',      'Edmonton',    '2026-12-05 03:00:00+00', 'seed', 'seed-020'),
  ('Crescent Fault',       'Paper Theatre',    'Toronto',     '2027-01-19 02:00:00+00', 'seed', 'seed-021'),
  ('Briar Static',         'Copper Arch',      'Boston',      '2027-03-07 03:00:00+00', 'seed', 'seed-022'),
  ('Tide Harrow',          'Signal Stage',     'Phoenix',     '2027-04-25 02:00:00+00', 'seed', 'seed-023'),
  ('Crimson North',        'Vortex Arena',     'Minneapolis', '2027-05-30 02:30:00+00', 'seed', 'seed-024'),
  ('Null Drift',           'Copper Arch',      'Boston',      '2027-07-13 02:00:00+00', 'seed', 'seed-025'),
  ('Dusk Ratchet',         'Signal Stage',     'Dallas',      '2027-08-01 02:30:00+00', 'seed', 'seed-026'),
  ('Hollow Passage',       'Iron Pavilion',    'Memphis',     '2025-02-07 03:00:00+00', 'seed', 'seed-027'),
  ('Crimson Tide',         'Iron Pavilion',    'Memphis',     '2025-06-14 02:00:00+00', 'seed', 'seed-028'),
  ('Lunar Overhang',       'Vortex Arena',     'Minneapolis', '2025-09-04 02:30:00+00', 'seed', 'seed-029'),
  ('Carbon Shore',         'Beacon Yard',      'Victoria',    '2026-03-21 03:00:00+00', 'seed', 'seed-030')
on conflict (source, source_id) do nothing;

-- DF-1: artists and tours for the dev shows. Event names stay as they are (rls_guard probes
-- "Crimson"). "Crimson Echo" has three shows so #130 can show several posts for one artist;
-- seed-007 and seed-010 are festival-style shows with no single artist (nil path).
-- Idempotent: re-running sets the same values, and it backfills dev databases seeded earlier.
update public.events e
set artist_name = v.artist_name, tour_name = v.tour_name
from (values
  ('seed-001', 'Crimson Echo', null::text),
  ('seed-002', 'The Drift', null),
  ('seed-003', 'Paper Wolves', null),
  ('seed-004', 'Velvet Machine', 'Static Bloom Tour'),
  ('seed-005', 'Harbour Bell', null),
  ('seed-006', 'Neon Undertow', 'Undertow World Tour'),
  ('seed-008', 'Cassette Futures', 'Side B Tour'),
  ('seed-009', 'Hollow Choir', null),
  ('seed-011', 'Crimson Echo', 'Echo Chamber Tour'),
  ('seed-012', 'Velvet Shore', null),
  ('seed-013', 'Midnight Bloom', null),
  ('seed-014', 'Solar Wraith', null),
  ('seed-015', 'Iron Pastoral', null),
  ('seed-016', 'Phantom Reel', null),
  ('seed-017', 'Glass Ladder', 'Higher Rungs Tour'),
  ('seed-018', 'Ember Circuit', null),
  ('seed-019', 'Stone Quill', 'Ink & Iron Tour'),
  ('seed-020', 'Wire Pastoral', 'Fieldwire Tour'),
  ('seed-021', 'Crescent Fault', 'Fault Lines Tour'),
  ('seed-022', 'Briar Static', null),
  ('seed-023', 'Tide Harrow', null),
  ('seed-024', 'Crimson Echo', 'Echo Chamber Tour'),
  ('seed-025', 'Null Drift', null),
  ('seed-026', 'Dusk Ratchet', null),
  ('seed-027', 'Hollow Passage', null),
  ('seed-028', 'Crimson Tide', null),
  ('seed-029', 'Lunar Overhang', null),
  ('seed-030', 'Carbon Shore', null)
) as v(source_id, artist_name, tour_name)
where e.source = 'seed' and e.source_id = v.source_id;
