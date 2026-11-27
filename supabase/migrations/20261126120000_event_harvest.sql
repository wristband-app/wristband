-- Event harvest: fill public.events from setlist.fm (past shows), Ticketmaster and SeatGeek
-- (upcoming), city by city, on a schedule (20261126130000_harvest_schedule.sql). The
-- `harvest-events` edge function does the API calls; everything here is for it.
--
--   events          + venue_region, venue_country, venue_lat/lng (geolocation), local_date
--   harvest_cities  which cities to fill, in priority order (Edmonton first)
--   harvest_state   per (source, city) progress cursor, so each run picks up where the last stopped
--   api_usage       calls per source per day, to stay inside each API's daily quota
--   harvest_settings daily call caps and the database-size guard
--   ingest_events() writes a batch, merging the same show reported by different sources
--   events_near()   upcoming / past shows within N km of a point (for "near me")
--
-- All harvest tables are service-role only (RLS on, explicit deny for clients).

-- ---------- events: location ------------------------------------------------------------

alter table public.events
  add column if not exists venue_region  text,
  add column if not exists venue_country text,
  add column if not exists venue_lat     double precision,
  add column if not exists venue_lng     double precision,
  add column if not exists local_date    date;

alter table public.events
  add constraint events_venue_region_shape
    check (venue_region is null or char_length(venue_region) between 1 and 80),
  add constraint events_venue_country_shape
    check (venue_country is null or venue_country ~ '^[A-Z]{2}$'),
  add constraint events_venue_coords
    check ((venue_lat is null) = (venue_lng is null)
           and (venue_lat is null or (venue_lat between -90 and 90 and venue_lng between -180 and 180)));

comment on column public.events.venue_lat is
  'Venue latitude (Ticketmaster / SeatGeek: the venue; setlist.fm: the city centre). Null when unknown.';
comment on column public.events.local_date is
  'Calendar date of the show where it happened. Used to match the same show across sources.';

create index if not exists events_venue_latlng_idx
  on public.events (venue_lat, venue_lng) where venue_lat is not null;
create index if not exists events_venue_city_lower_idx
  on public.events (lower(venue_city));
create index if not exists events_match_idx
  on public.events (lower(coalesce(artist_name, name)), local_date);

-- ---------- harvest tables ----------------------------------------------------------------

create table public.harvest_cities (
  id                 serial primary key,
  name               text not null,
  region_code        text,
  country_code       text not null check (country_code ~ '^[A-Z]{2}$'),
  lat                double precision not null check (lat between -90 and 90),
  lng                double precision not null check (lng between -180 and 180),
  -- Lower runs first. Edmonton 1, Canada 10–99, United States 100+.
  priority           int not null,
  enabled            boolean not null default true,
  -- Looked up once by the function (setlist.fm's own city id).
  setlistfm_city_id  text,
  unique (name, region_code, country_code)
);

create table public.harvest_state (
  source       text not null check (source in ('setlistfm', 'ticketmaster', 'seatgeek')),
  city_id      int  not null references public.harvest_cities(id) on delete cascade,
  cursor       jsonb not null default '{}'::jsonb,
  next_run_at  timestamptz not null default now(),
  backfilled   boolean not null default false,
  imported     int not null default 0,
  calls        int not null default 0,
  last_error   text,
  updated_at   timestamptz not null default now(),
  primary key (source, city_id)
);

create table public.api_usage (
  source text not null,
  day    date not null,
  calls  int  not null default 0,
  primary key (source, day)
);

create table public.harvest_settings (
  id            boolean primary key default true check (id),
  -- Daily call caps for the scheduled harvest. In-app searches use what's left.
  daily_limits  jsonb  not null default '{"setlistfm": 1300, "ticketmaster": 4300, "seatgeek": 4000}'::jsonb,
  -- setlist.fm backfilling pauses above this database size (upcoming shows keep updating).
  -- The free plan allows 500 MB; raise this after upgrading.
  max_db_bytes  bigint not null default 440401920, -- 420 MB
  paused        boolean not null default false
);
insert into public.harvest_settings default values on conflict do nothing;

do $$
declare t text;
begin
  foreach t in array array['harvest_cities', 'harvest_state', 'api_usage', 'harvest_settings'] loop
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "%s no client access" on public.%I for select to authenticated using (false)', t, t);
  end loop;
end $$;

-- ---------- cities ------------------------------------------------------------------------

insert into public.harvest_cities (name, region_code, country_code, lat, lng, priority) values
  ('Edmonton',       'AB', 'CA', 53.5461, -113.4938,   1),
  ('Calgary',        'AB', 'CA', 51.0447, -114.0719,  10),
  ('Vancouver',      'BC', 'CA', 49.2827, -123.1207,  11),
  ('Toronto',        'ON', 'CA', 43.6532,  -79.3832,  12),
  ('Montreal',       'QC', 'CA', 45.5017,  -73.5673,  13),
  ('Ottawa',         'ON', 'CA', 45.4215,  -75.6972,  14),
  ('Winnipeg',       'MB', 'CA', 49.8951,  -97.1384,  15),
  ('Victoria',       'BC', 'CA', 48.4284, -123.3656,  16),
  ('Quebec City',    'QC', 'CA', 46.8139,  -71.2080,  17),
  ('Halifax',        'NS', 'CA', 44.6488,  -63.5752,  18),
  ('Saskatoon',      'SK', 'CA', 52.1332, -106.6700,  19),
  ('Regina',         'SK', 'CA', 50.4452, -104.6189,  20),
  ('Hamilton',       'ON', 'CA', 43.2557,  -79.8711,  21),
  ('London',         'ON', 'CA', 42.9849,  -81.2453,  22),
  ('Kitchener',      'ON', 'CA', 43.4516,  -80.4925,  23),
  ('Kelowna',        'BC', 'CA', 49.8880, -119.4960,  24),
  ('Red Deer',       'AB', 'CA', 52.2681, -113.8112,  25),
  ('Lethbridge',     'AB', 'CA', 49.6956, -112.8451,  26),
  ('St. John''s',    'NL', 'CA', 47.5615,  -52.7126,  27),
  ('Moncton',        'NB', 'CA', 46.0878,  -64.7782,  28),
  ('New York',       'NY', 'US', 40.7128,  -74.0060, 100),
  ('Brooklyn',       'NY', 'US', 40.6782,  -73.9442, 101),
  ('Los Angeles',    'CA', 'US', 34.0522, -118.2437, 102),
  ('Chicago',        'IL', 'US', 41.8781,  -87.6298, 103),
  ('Seattle',        'WA', 'US', 47.6062, -122.3321, 104),
  ('Portland',       'OR', 'US', 45.5152, -122.6784, 105),
  ('San Francisco',  'CA', 'US', 37.7749, -122.4194, 106),
  ('Oakland',        'CA', 'US', 37.8044, -122.2712, 107),
  ('Denver',         'CO', 'US', 39.7392, -104.9903, 108),
  ('Austin',         'TX', 'US', 30.2672,  -97.7431, 109),
  ('Nashville',      'TN', 'US', 36.1627,  -86.7816, 110),
  ('Boston',         'MA', 'US', 42.3601,  -71.0589, 111),
  ('Philadelphia',   'PA', 'US', 39.9526,  -75.1652, 112),
  ('Washington',     'DC', 'US', 38.9072,  -77.0369, 113),
  ('Atlanta',        'GA', 'US', 33.7490,  -84.3880, 114),
  ('Minneapolis',    'MN', 'US', 44.9778,  -93.2650, 115),
  ('Detroit',        'MI', 'US', 42.3314,  -83.0458, 116),
  ('Las Vegas',      'NV', 'US', 36.1699, -115.1398, 117),
  ('Phoenix',        'AZ', 'US', 33.4484, -112.0740, 118),
  ('Dallas',         'TX', 'US', 32.7767,  -96.7970, 119),
  ('Houston',        'TX', 'US', 29.7604,  -95.3698, 120),
  ('Miami',          'FL', 'US', 25.7617,  -80.1918, 121),
  ('New Orleans',    'LA', 'US', 29.9511,  -90.0715, 122),
  ('San Diego',      'CA', 'US', 32.7157, -117.1611, 123),
  ('Salt Lake City', 'UT', 'US', 40.7608, -111.8910, 124),
  ('Spokane',        'WA', 'US', 47.6588, -117.4260, 125),
  ('Boise',          'ID', 'US', 43.6150, -116.2023, 126),
  ('Columbus',       'OH', 'US', 39.9612,  -82.9988, 127),
  ('Cleveland',      'OH', 'US', 41.4993,  -81.6944, 128),
  ('Pittsburgh',     'PA', 'US', 40.4406,  -79.9959, 129),
  ('St. Louis',      'MO', 'US', 38.6270,  -90.1994, 130),
  ('Kansas City',    'MO', 'US', 39.0997,  -94.5786, 131),
  ('Milwaukee',      'WI', 'US', 43.0389,  -87.9065, 132),
  ('Indianapolis',   'IN', 'US', 39.7684,  -86.1581, 133),
  ('Charlotte',      'NC', 'US', 35.2271,  -80.8431, 134),
  ('Raleigh',        'NC', 'US', 35.7796,  -78.6382, 135),
  ('Orlando',        'FL', 'US', 28.5383,  -81.3792, 136),
  ('Tampa',          'FL', 'US', 27.9506,  -82.4572, 137),
  ('Sacramento',     'CA', 'US', 38.5816, -121.4944, 138)
on conflict (name, region_code, country_code) do nothing;

-- ---------- helpers (service role only) ----------------------------------------------------

-- Counts `p_calls` against today's (UTC) quota for `p_source`. False (and nothing counted) when
-- it would go over `p_limit`.
create or replace function public.take_api_budget(p_source text, p_calls int, p_limit int)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_calls int;
begin
  insert into public.api_usage as u (source, day, calls)
  values (p_source, (now() at time zone 'utc')::date, p_calls)
  on conflict (source, day) do update
    set calls = u.calls + excluded.calls
    where u.calls + excluded.calls <= p_limit
  returning u.calls into v_calls;
  return v_calls is not null and v_calls <= p_limit;
end;
$$;

-- Settings plus whether there is room to keep backfilling.
create or replace function public.harvest_config()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'daily_limits', s.daily_limits,
    'paused', s.paused,
    'db_bytes', pg_catalog.pg_database_size(pg_catalog.current_database()),
    'max_db_bytes', s.max_db_bytes,
    'room', pg_catalog.pg_database_size(pg_catalog.current_database()) < s.max_db_bytes)
  from public.harvest_settings s;
$$;

-- The next (source, city) that is due, lowest priority number first. Creates missing state rows
-- so newly added cities join the queue automatically.
create or replace function public.harvest_next(p_source text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v jsonb;
begin
  insert into public.harvest_state (source, city_id)
  select p_source, c.id from public.harvest_cities c where c.enabled
  on conflict do nothing;

  select jsonb_build_object(
      'city_id', c.id, 'name', c.name, 'region_code', c.region_code,
      'country_code', c.country_code, 'lat', c.lat, 'lng', c.lng,
      'setlistfm_city_id', c.setlistfm_city_id,
      'cursor', s.cursor, 'backfilled', s.backfilled)
    into v
  from public.harvest_state s
  join public.harvest_cities c on c.id = s.city_id
  where s.source = p_source and c.enabled and s.next_run_at <= now()
  order by c.priority, s.next_run_at
  limit 1;
  return v;
end;
$$;

create or replace function public.harvest_save(
  p_source text, p_city_id int, p_cursor jsonb, p_next_run_at timestamptz,
  p_backfilled boolean, p_imported int, p_calls int, p_error text default null)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.harvest_state
     set cursor = p_cursor,
         next_run_at = p_next_run_at,
         backfilled = backfilled or p_backfilled,
         imported = imported + greatest(p_imported, 0),
         calls = calls + greatest(p_calls, 0),
         last_error = p_error,
         updated_at = now()
   where source = p_source and city_id = p_city_id;
$$;

create or replace function public.harvest_set_setlist_city(p_city_id int, p_setlist_city_id text)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.harvest_cities set setlistfm_city_id = p_setlist_city_id where id = p_city_id;
$$;

-- Writes a batch of events (JSON array of event rows). For each row:
--   1. same (source, source_id) already stored → refresh it;
--   2. the same show from another source (same artist, same local date, same city / venue) →
--      fill in what that row is missing (venue coordinates beat city-centre ones) and skip;
--   3. otherwise insert.
-- Malformed rows are skipped. Returns {"inserted", "updated", "merged", "skipped"}.
create or replace function public.ingest_events(p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r          jsonb;
  v_id       uuid;
  v_source   text;
  v_sid      text;
  v_name     text;
  v_venue    text;
  v_city     text;
  v_region   text;
  v_country  text;
  v_artist   text;
  v_tour     text;
  v_url      text;
  v_starts   timestamptz;
  v_local    date;
  v_lat      double precision;
  v_lng      double precision;
  v_inserted int := 0;
  v_updated  int := 0;
  v_merged   int := 0;
  v_skipped  int := 0;
begin
  if jsonb_typeof(p_rows) <> 'array' then
    raise exception 'ingest_events: expected a JSON array' using errcode = '22023';
  end if;

  for r in select value from jsonb_array_elements(p_rows) loop
    begin
      v_source  := nullif(btrim(r ->> 'source'), '');
      v_sid     := left(nullif(btrim(r ->> 'source_id'), ''), 200);
      v_name    := left(nullif(btrim(regexp_replace(r ->> 'name', '[[:cntrl:]]', '', 'g')), ''), 200);
      v_venue   := left(nullif(btrim(regexp_replace(r ->> 'venue_name', '[[:cntrl:]]', '', 'g')), ''), 200);
      v_city    := left(nullif(btrim(r ->> 'venue_city'), ''), 120);
      v_region  := left(nullif(btrim(r ->> 'venue_region'), ''), 80);
      v_country := upper(nullif(btrim(r ->> 'venue_country'), ''));
      v_artist  := btrim(left(nullif(btrim(regexp_replace(r ->> 'artist_name', '[[:cntrl:]]', '', 'g')), ''), 100));
      v_tour    := btrim(left(nullif(btrim(regexp_replace(r ->> 'tour_name', '[[:cntrl:]]', '', 'g')), ''), 100));
      v_url     := nullif(r ->> 'source_url', '');
      v_starts  := (r ->> 'starts_at')::timestamptz;
      v_local   := nullif(r ->> 'local_date', '')::date;
      v_lat     := nullif(r ->> 'venue_lat', '')::double precision;
      v_lng     := nullif(r ->> 'venue_lng', '')::double precision;

      if v_country is not null and v_country !~ '^[A-Z]{2}$' then v_country := null; end if;
      if v_url is not null and (v_url !~ '^https://' or char_length(v_url) > 500) then v_url := null; end if;
      if v_lat is null or v_lng is null or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
        v_lat := null; v_lng := null;
      end if;
      if v_artist = '' then v_artist := null; end if;
      if v_tour = '' then v_tour := null; end if;

      if v_source is null or v_sid is null or v_name is null or v_venue is null or v_starts is null then
        v_skipped := v_skipped + 1;
        continue;
      end if;

      -- 1. Same row from the same source: refresh.
      update public.events e
         set name = v_name, venue_name = v_venue,
             venue_city = coalesce(v_city, e.venue_city),
             venue_region = coalesce(v_region, e.venue_region),
             venue_country = coalesce(v_country, e.venue_country),
             starts_at = v_starts,
             local_date = coalesce(v_local, e.local_date),
             artist_name = coalesce(v_artist, e.artist_name),
             tour_name = coalesce(v_tour, e.tour_name),
             source_url = coalesce(v_url, e.source_url),
             venue_lat = coalesce(v_lat, e.venue_lat),
             venue_lng = coalesce(v_lng, e.venue_lng)
       where e.source = v_source and e.source_id = v_sid
       returning e.id into v_id;
      if found then
        v_updated := v_updated + 1;
        continue;
      end if;

      -- 2. Same show from another source.
      select e.id into v_id
        from public.events e
       where lower(coalesce(e.artist_name, e.name)) = lower(coalesce(v_artist, v_name))
         and e.source <> v_source
         and (
           (e.local_date is not null and v_local is not null and e.local_date = v_local)
           or ((e.local_date is null or v_local is null)
               and e.starts_at between v_starts - interval '18 hours' and v_starts + interval '18 hours')
         )
         and (
           (e.venue_city is not null and v_city is not null and lower(e.venue_city) = lower(v_city))
           or lower(e.venue_name) = lower(v_venue)
           or (e.venue_lat is not null and v_lat is not null
               and abs(e.venue_lat - v_lat) < 0.05 and abs(e.venue_lng - v_lng) < 0.08)
         )
       limit 1;
      if v_id is not null then
        update public.events e
           set venue_city = coalesce(e.venue_city, v_city),
               venue_region = coalesce(e.venue_region, v_region),
               venue_country = coalesce(e.venue_country, v_country),
               local_date = coalesce(e.local_date, v_local),
               artist_name = coalesce(e.artist_name, v_artist),
               tour_name = coalesce(e.tour_name, v_tour),
               source_url = coalesce(e.source_url, v_url),
               -- setlist.fm only knows the city centre; a venue's own coordinates win.
               venue_lat = case when e.venue_lat is null or (e.source = 'setlistfm' and v_source <> 'setlistfm' and v_lat is not null)
                                then coalesce(v_lat, e.venue_lat) else e.venue_lat end,
               venue_lng = case when e.venue_lng is null or (e.source = 'setlistfm' and v_source <> 'setlistfm' and v_lng is not null)
                                then coalesce(v_lng, e.venue_lng) else e.venue_lng end
         where e.id = v_id;
        v_merged := v_merged + 1;
        continue;
      end if;

      -- 3. New show.
      insert into public.events
        (name, venue_name, venue_city, venue_region, venue_country, starts_at, local_date,
         source, source_id, source_url, artist_name, tour_name, venue_lat, venue_lng)
      values
        (v_name, v_venue, v_city, v_region, v_country, v_starts, v_local,
         v_source, v_sid, v_url, v_artist, v_tour, v_lat, v_lng)
      on conflict (source, source_id) do nothing;
      if found then v_inserted := v_inserted + 1; else v_skipped := v_skipped + 1; end if;
    exception when others then
      v_skipped := v_skipped + 1;
    end;
  end loop;

  return jsonb_build_object('inserted', v_inserted, 'updated', v_updated,
                            'merged', v_merged, 'skipped', v_skipped);
end;
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.take_api_budget(text, int, int)',
    'public.harvest_config()',
    'public.harvest_next(text)',
    'public.harvest_save(text, int, jsonb, timestamptz, boolean, int, int, text)',
    'public.harvest_set_setlist_city(int, text)',
    'public.ingest_events(jsonb)'
  ] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;

-- ---------- geolocation: shows near a point ------------------------------------------------

-- Shows within p_radius_km of (p_lat, p_lng), soonest first. Defaults to upcoming shows; pass
-- p_from => null for all dates. Security invoker: the events select policies apply as usual.
create or replace function public.events_near(
  p_lat double precision,
  p_lng double precision,
  p_radius_km double precision default 50,
  p_from timestamptz default now(),
  p_to timestamptz default null,
  p_limit int default 100
)
returns setof public.events
language sql
stable
security invoker
set search_path = ''
as $$
  with b as (
    select least(greatest(p_radius_km, 1), 500) as km,
           least(greatest(p_radius_km, 1), 500) / 111.0 as dlat,
           least(greatest(p_radius_km, 1), 500) / (111.0 * greatest(cos(radians(p_lat)), 0.01)) as dlng
  )
  select e.*
    from public.events e, b
   where e.venue_lat between p_lat - b.dlat and p_lat + b.dlat
     and e.venue_lng between p_lng - b.dlng and p_lng + b.dlng
     and (p_from is null or e.starts_at >= p_from)
     and (p_to is null or e.starts_at < p_to)
     and 2 * 6371 * asin(sqrt(
           power(sin(radians(e.venue_lat - p_lat) / 2), 2)
           + cos(radians(p_lat)) * cos(radians(e.venue_lat)) * power(sin(radians(e.venue_lng - p_lng) / 2), 2)
         )) <= b.km
   order by e.starts_at
   limit least(greatest(p_limit, 1), 500);
$$;

revoke all on function public.events_near(double precision, double precision, double precision, timestamptz, timestamptz, int) from public;
grant execute on function public.events_near(double precision, double precision, double precision, timestamptz, timestamptz, int) to anon, authenticated;
