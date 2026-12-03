-- Seed: 30 fictional live-event rows for local development and F2 Search screen.
-- All artist and venue names are invented; none are real trademarks. Exception: the 8 Edmonton
-- Explore rows use real venue and team names (dev-only, from the Explore design), as do Daniel Caesar's
-- 5 August 2026 dates (dev-only, from the v7 search design); both blocks are at the end.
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

-- Explore (issue #153): 8 Edmonton events matching the Explore design reference. Dates are relative
-- to today (Edmonton time) so the rows stay upcoming; re-seeding refreshes them. Images stay null
-- (the UI draws placeholders). location is generated from venue_lat / venue_lng.
insert into public.events
  (name, venue_name, venue_city, venue_region, venue_country, venue_lat, venue_lng, category,
   starts_at, doors_at, ends_at, local_date, price_min_cents, price_currency,
   source, source_id, source_url, image_url, thumb_url)
select
  s.name, s.venue_name, 'Edmonton', 'AB', 'CA', s.lat, s.lng, s.category,
  (date_trunc('day', now() at time zone 'America/Edmonton') + make_interval(days => s.day) + s.start_time)
    at time zone 'America/Edmonton',
  case when s.doors_time is not null then
    (date_trunc('day', now() at time zone 'America/Edmonton') + make_interval(days => s.day) + s.doors_time)
      at time zone 'America/Edmonton' end,
  case when s.end_day is not null then
    (date_trunc('day', now() at time zone 'America/Edmonton') + make_interval(days => s.end_day) + s.end_time)
      at time zone 'America/Edmonton' end,
  (date_trunc('day', now() at time zone 'America/Edmonton') + make_interval(days => s.day))::date,
  s.price, 'CAD',
  'seed', s.source_id, 'https://example.com/tickets/' || s.slug, null, null
from (values
  ('seed-explore-01', 'night-fever',       'Night Fever',       'Rogers Place',      'concert',  53.5469, -113.4979,  2, time '20:00', time '19:00', null::int, null::time, 7900),
  ('seed-explore-02', 'juniper-static',    'Juniper Static',    'The Starlite Room', 'club',     53.5437, -113.4936,  3, time '21:00', null::time,  null,      null,       2500),
  ('seed-explore-03', 'winter-light-fest', 'Winter Light Fest', 'Borden Park',       'festival', 53.5713, -113.4626,  9, time '17:00', null,        11,        time '23:00', 4500),
  ('seed-explore-04', 'glass-coast',       'Glass Coast',       'Midway',            'concert',  53.4985, -113.4970, 10, time '20:00', null,        null,      null,       3800),
  ('seed-explore-05', 'field-notes',       'Field Notes',       'Winspear Centre',   'theatre',  53.5442, -113.4879,  1, time '19:30', null,        null,      null,       4200),
  ('seed-explore-06', 'afterglow',         'Afterglow',         'Union Hall',        'club',     53.4995, -113.5135,  2, time '22:00', null,        null,      null,       2000),
  ('seed-explore-07', 'folk-fest-social',  'Folk Fest Social',  'Gallagher Park',    'festival', 53.5329, -113.4676, 18, time '14:00', null,        null,      null,          0),
  ('seed-explore-08', 'oilers-vs-flames',  'Oilers vs Flames',  'Rogers Place',      'sports',   53.5469, -113.4979,  3, time '19:00', null,        null,      null,       9500)
) as s(source_id, slug, name, venue_name, category, lat, lng, day, start_time, doors_time, end_day, end_time, price)
on conflict (source, source_id) do update set
  name = excluded.name, venue_name = excluded.venue_name, venue_city = excluded.venue_city,
  venue_region = excluded.venue_region, venue_country = excluded.venue_country,
  venue_lat = excluded.venue_lat, venue_lng = excluded.venue_lng, category = excluded.category,
  starts_at = excluded.starts_at, doors_at = excluded.doors_at, ends_at = excluded.ends_at,
  local_date = excluded.local_date, price_min_cents = excluded.price_min_cents,
  price_currency = excluded.price_currency, source_url = excluded.source_url,
  image_url = excluded.image_url, thumb_url = excluded.thumb_url;

-- F-SEARCH (issue #177): Daniel Caesar's five August 2026 dates from the v7 search design. All 8 pm local,
-- all past as of Dec 2026 (so on_tour is false and Upcoming is empty). Images stay null (placeholders).
-- The events_sync_artist_insert trigger creates the artist. Re-seeding refreshes the rows.
insert into public.events
  (name, artist_name, venue_name, venue_city, venue_region, venue_country, venue_lat, venue_lng, category,
   starts_at, local_date, source, source_id)
values
  ('Daniel Caesar', 'Daniel Caesar', 'Scotiabank Arena',      'Toronto',   'ON', 'CA', 43.6435,  -79.3791,  'concert', '2026-08-04 00:00:00+00', '2026-08-03', 'seed', 'seed-dc-01'),
  ('Daniel Caesar', 'Daniel Caesar', 'Rogers Place',          'Edmonton',  'AB', 'CA', 53.5469,  -113.4979, 'concert', '2026-08-14 02:00:00+00', '2026-08-13', 'seed', 'seed-dc-02'),
  ('Daniel Caesar', 'Daniel Caesar', 'Scotiabank Saddledome', 'Calgary',   'AB', 'CA', 51.0374,  -114.0519, 'concert', '2026-08-15 02:00:00+00', '2026-08-14', 'seed', 'seed-dc-03'),
  ('Daniel Caesar', 'Daniel Caesar', 'Rogers Arena',          'Vancouver', 'BC', 'CA', 49.2778,  -123.1089, 'concert', '2026-08-17 03:00:00+00', '2026-08-16', 'seed', 'seed-dc-04'),
  ('Daniel Caesar', 'Daniel Caesar', 'Rogers Arena',          'Vancouver', 'BC', 'CA', 49.2778,  -123.1089, 'concert', '2026-08-18 03:00:00+00', '2026-08-17', 'seed', 'seed-dc-05')
on conflict (source, source_id) do update set
  name = excluded.name, artist_name = excluded.artist_name, venue_name = excluded.venue_name,
  venue_city = excluded.venue_city, venue_region = excluded.venue_region, venue_country = excluded.venue_country,
  venue_lat = excluded.venue_lat, venue_lng = excluded.venue_lng, category = excluded.category,
  starts_at = excluded.starts_at, local_date = excluded.local_date;
