-- Explore data (issue #153): the data layer for the Explore map. No UI.
--
--   events        + category, ends_at, doors_at, price_min_cents / price_currency, image_url,
--                   thumb_url (all nullable, shape-checked) and a PostGIS `location` generated from
--                   venue_lat / venue_lng with a GiST index. venue_lat / venue_lng stay the only
--                   written coordinate columns.
--   event_rsvps   going / interested, visible to the owner and to people who follow them
--   explore_events(...)  upcoming events in a map box with friends going, counts, distance, the
--                   caller's RSVP and saved flag. SECURITY INVOKER: RLS does the filtering.
--   ingest_events        redefined from 20261127120000_setlist_same_show.sql; stores the new fields
--   export_my_data       redefined from 20261122120000_wristband_photos.sql; adds event_rsvps
--
-- Adding the STORED location column rewrites events once (ACCESS EXCLUSIVE for the duration).
-- Images are hotlinked; nothing is copied to Storage.

create extension if not exists postgis with schema extensions;

-- ---------- events: new columns -----------------------------------------------------------

alter table public.events
  add column if not exists category        text,
  add column if not exists ends_at         timestamptz,
  add column if not exists doors_at        timestamptz,
  add column if not exists price_min_cents int,
  add column if not exists price_currency  text,
  add column if not exists image_url       text,
  add column if not exists thumb_url       text;

alter table public.events
  add constraint events_category_check
    check (category is null or category in ('concert', 'festival', 'club', 'theatre', 'sports')),
  add constraint events_ends_at_check
    check (ends_at is null or ends_at >= starts_at),
  add constraint events_price_min_cents_check
    check (price_min_cents is null or price_min_cents between 0 and 100000000),
  add constraint events_price_currency_check
    check (price_currency is null or price_currency ~ '^[A-Z]{3}$'),
  add constraint events_price_pair_check
    check ((price_min_cents is null) = (price_currency is null)),
  add constraint events_image_url_check
    check (image_url is null or (image_url ~ '^https://' and char_length(image_url) <= 1000)),
  add constraint events_thumb_url_check
    check (thumb_url is null or (thumb_url ~ '^https://' and char_length(thumb_url) <= 1000));

comment on column public.events.category is 'concert | festival | club | theatre | sports. Null reads as concert (the harvest is music-only).';
comment on column public.events.ends_at is 'End time when the source gives a full date-time; never before starts_at.';
comment on column public.events.doors_at is 'Doors time. No source writes it yet; only the dev seed.';
comment on column public.events.price_min_cents is 'Lowest known price in minor units; set together with price_currency.';
comment on column public.events.price_currency is 'ISO 4217 code for price_min_cents.';
comment on column public.events.image_url is 'Hotlinked https image (source CDN). Not copied to Storage.';
comment on column public.events.thumb_url is 'Hotlinked https thumbnail; clients fall back to image_url.';

-- ---------- events.location: generated from venue_lat / venue_lng -------------------------
-- st_makepoint is strict, so a null lat or lng gives a null location. Clients can't write it.

alter table public.events
  add column if not exists location extensions.geography(Point, 4326)
    generated always as (
      extensions.st_setsrid(extensions.st_makepoint(venue_lng, venue_lat), 4326)::extensions.geography
    ) stored;

comment on column public.events.location is 'Generated from venue_lng / venue_lat. Read-only.';

create index if not exists events_location_gist on public.events using gist (location);

-- ---------- event_rsvps -------------------------------------------------------------------

create table public.event_rsvps (
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  event_id   uuid        not null references public.events(id)   on delete cascade,
  status     text        not null check (status in ('going', 'interested')),
  created_at timestamptz not null default now(),
  primary key (user_id, event_id)
);

create index event_rsvps_event_idx on public.event_rsvps (event_id, status);

revoke all on public.event_rsvps from anon;

alter table public.event_rsvps enable row level security;

-- Same "friends" rule as wristbands select visible: my own, or people I follow; never anyone
-- in a block with me. RSVPs have no per-row visibility.
create policy "event_rsvps select visible"
  on public.event_rsvps for select
  to authenticated
  using (
    not public.is_blocked_with(user_id)
    and (
      user_id = (select auth.uid())
      or exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.followee_id = event_rsvps.user_id
      )
    )
  );

create policy "event_rsvps insert self"
  on public.event_rsvps for insert
  to authenticated
  with check (user_id = (select auth.uid()));

-- PostgREST upsert (on conflict do update) needs the update policy.
create policy "event_rsvps update self"
  on public.event_rsvps for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "event_rsvps delete self"
  on public.event_rsvps for delete
  to authenticated
  using (user_id = (select auth.uid()));

-- ---------- ingest_events: also stores the Explore fields ---------------------------------
-- Copied from 20261127120000_setlist_same_show.sql. Only the Explore fields are new.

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
  v_category text;
  v_ends     timestamptz;
  v_price    int;
  v_currency text;
  v_image    text;
  v_thumb    text;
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
      v_category := nullif(btrim(r ->> 'category'), '');
      v_currency := nullif(btrim(r ->> 'price_currency'), '');
      v_image   := nullif(r ->> 'image_url', '');
      v_thumb   := nullif(r ->> 'thumb_url', '');
      -- Explore fields never skip a row: a value that doesn't parse or fit is dropped on its own.
      v_price := case when r ->> 'price_min_cents' ~ '^[0-9]{1,9}$' then (r ->> 'price_min_cents')::int end;
      begin
        v_ends := nullif(r ->> 'ends_at', '')::timestamptz;
      exception when others then
        v_ends := null;
      end;

      if v_country is not null and v_country !~ '^[A-Z]{2}$' then v_country := null; end if;
      if v_url is not null and (v_url !~ '^https://' or char_length(v_url) > 500) then v_url := null; end if;
      if v_lat is null or v_lng is null or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
        v_lat := null; v_lng := null;
      end if;
      if v_category is not null and v_category not in ('concert', 'festival', 'club', 'theatre', 'sports') then
        v_category := null;
      end if;
      -- Price and currency live and die together (events_price_pair_check).
      if v_price is null or v_price > 100000000 or v_currency is null or v_currency !~ '^[A-Z]{3}$' then
        v_price := null; v_currency := null;
      end if;
      if v_image is not null and (v_image !~ '^https://' or char_length(v_image) > 1000) then v_image := null; end if;
      if v_thumb is not null and (v_thumb !~ '^https://' or char_length(v_thumb) > 1000) then v_thumb := null; end if;
      if v_ends is not null and v_starts is not null and v_ends < v_starts then v_ends := null; end if;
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
             venue_lng = coalesce(v_lng, e.venue_lng),
             category = coalesce(v_category, e.category),
             image_url = coalesce(v_image, e.image_url),
             thumb_url = coalesce(v_thumb, e.thumb_url),
             price_min_cents = case when v_price is not null then v_price else e.price_min_cents end,
             price_currency = case when v_price is not null then v_currency else e.price_currency end,
             -- a moved start can leave an old end before it; drop that end rather than fail the check
             ends_at = case when coalesce(v_ends, e.ends_at) >= v_starts then coalesce(v_ends, e.ends_at) end
       where e.source = v_source and e.source_id = v_sid
       returning e.id into v_id;
      if found then
        v_updated := v_updated + 1;
        continue;
      end if;

      -- 2. The same show already stored: from another source, or a second setlist.fm setlist
      -- for the same artist, day and venue.
      select e.id into v_id
        from public.events e
       where lower(coalesce(e.artist_name, e.name)) = lower(coalesce(v_artist, v_name))
         and (e.source <> v_source
              or (v_source = 'setlistfm' and e.source = 'setlistfm' and lower(e.venue_name) = lower(v_venue)))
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
                                then coalesce(v_lng, e.venue_lng) else e.venue_lng end,
               -- first non-null wins; price and currency fill together
               category = coalesce(e.category, v_category),
               image_url = coalesce(e.image_url, v_image),
               thumb_url = coalesce(e.thumb_url, v_thumb),
               price_min_cents = case when e.price_min_cents is null then v_price else e.price_min_cents end,
               price_currency = case when e.price_min_cents is null then v_currency else e.price_currency end,
               ends_at = coalesce(e.ends_at, case when v_ends >= e.starts_at then v_ends end)
         where e.id = v_id;
        v_merged := v_merged + 1;
        continue;
      end if;

      -- 3. New show.
      insert into public.events
        (name, venue_name, venue_city, venue_region, venue_country, starts_at, local_date,
         source, source_id, source_url, artist_name, tour_name, venue_lat, venue_lng,
         category, ends_at, price_min_cents, price_currency, image_url, thumb_url)
      values
        (v_name, v_venue, v_city, v_region, v_country, v_starts, v_local,
         v_source, v_sid, v_url, v_artist, v_tour, v_lat, v_lng,
         v_category, v_ends, v_price, v_currency, v_image, v_thumb)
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

revoke all on function public.ingest_events(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_events(jsonb) to service_role;

-- ---------- explore_events -----------------------------------------------------------------
-- SECURITY INVOKER: friends data comes only through the event_rsvps and profiles policies, which
-- also drop blocked users. With search_path = '' the PostGIS operator must be schema-qualified.
-- The box is capped at 500 events (by start) before the per-event friend lookups run; a map box
-- is small, and this keeps a continent-sized box from fanning out.
create or replace function public.explore_events(
  min_lng   double precision,
  min_lat   double precision,
  max_lng   double precision,
  max_lat   double precision,
  categories text[] default null,
  from_ts   timestamptz default null,
  to_ts     timestamptz default null,
  q         text default null,
  sort      text default 'soonest',
  user_lng  double precision default null,
  user_lat  double precision default null,
  lim       int default 100
)
returns table (
  id uuid, name text, category text, venue_name text, venue_city text,
  lat double precision, lng double precision,
  starts_at timestamptz, doors_at timestamptz, ends_at timestamptz,
  price_min_cents int, price_currency text, ticket_url text,
  image_url text, thumb_url text, artist_name text, is_new boolean,
  friends_going jsonb, friends_going_count int, friends_interested_count int,
  distance_m double precision, my_status text, saved boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select
      auth.uid() as uid,
      case when user_lng is not null and user_lat is not null
           then extensions.st_setsrid(extensions.st_makepoint(user_lng, user_lat), 4326)::extensions.geography
      end as point,
      nullif(btrim(q), '') as term,
      -- Escape LIKE wildcards so "%" or "_" match literally (same as search_events).
      replace(replace(replace(coalesce(btrim(q), ''), '\', '\\'), '%', '\%'), '_', '\_') as esc
  ),
  base as (
    select e.*
    from public.events e, me
    where min_lng <= max_lng  -- a box across the antimeridian returns nothing in v1
      and e.location operator(extensions.&&)
          extensions.st_makeenvelope(min_lng, min_lat, max_lng, max_lat, 4326)::extensions.geography
      and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()
      -- Overlap with the window, using the same likely end as the "upcoming" line above, so
      -- from_ts = now() keeps a show that started this evening (no end time) like a null from_ts does.
      and (from_ts is null or coalesce(e.ends_at, e.starts_at + interval '4 hours') >= from_ts)
      and (to_ts is null or e.starts_at < to_ts)
      and (categories is null or cardinality(categories) = 0
           or coalesce(e.category, 'concert') = any (categories))
      and (me.term is null
           or e.name ilike '%' || me.esc || '%'
           or e.venue_name ilike '%' || me.esc || '%'
           or e.artist_name ilike '%' || me.esc || '%'
           or coalesce(e.category, 'concert') ilike me.esc || '%')
    order by e.starts_at, e.id
    limit 500
  ),
  enriched as (
    select
      b.id, b.name, coalesce(b.category, 'concert') as category, b.venue_name, b.venue_city,
      b.venue_lat as lat, b.venue_lng as lng,
      b.starts_at, b.doors_at, b.ends_at,
      b.price_min_cents, b.price_currency,
      case when b.source in ('ticketmaster', 'seatgeek', 'seed') then b.source_url end as ticket_url,
      b.image_url, b.thumb_url, b.artist_name,
      b.created_at > now() - interval '7 days' as is_new,
      fr.going as friends_going,
      fr.going_n as friends_going_count,
      fr.interested_n as friends_interested_count,
      case when me.point is not null then extensions.st_distance(b.location, me.point) end as distance_m,
      (select r.status from public.event_rsvps r
        where r.event_id = b.id and r.user_id = me.uid) as my_status,
      exists (select 1 from public.saved_events s
               where s.event_id = b.id and s.user_id = me.uid) as saved
    from base b
    cross join me
    cross join lateral (
      select
        count(*) filter (where s.status = 'going')::int as going_n,
        count(*) filter (where s.status = 'interested')::int as interested_n,
        coalesce(
          jsonb_agg(s.obj order by s.created_at desc) filter (where s.status = 'going' and s.nth <= 3),
          '[]'::jsonb) as going
      from (
        select r.status, r.created_at,
               row_number() over (partition by r.status order by r.created_at desc, r.user_id) as nth,
               jsonb_build_object('id', p.id, 'username', p.username::text,
                                  'display_name', p.display_name, 'avatar_url', p.avatar_url) as obj
        from public.event_rsvps r
        join public.follows fo on fo.follower_id = me.uid and fo.followee_id = r.user_id
        join public.profiles p on p.id = r.user_id
        where r.event_id = b.id and r.user_id <> me.uid
      ) s
    ) fr
  )
  select
    x.id, x.name, x.category, x.venue_name, x.venue_city, x.lat, x.lng,
    x.starts_at, x.doors_at, x.ends_at, x.price_min_cents, x.price_currency, x.ticket_url,
    x.image_url, x.thumb_url, x.artist_name, x.is_new,
    x.friends_going, x.friends_going_count, x.friends_interested_count,
    x.distance_m, x.my_status, x.saved
  from enriched x
  order by
    case when sort = 'closest' then x.distance_m end asc nulls last,
    case when sort = 'friends' then x.friends_going_count end desc,
    x.starts_at, x.id
  limit least(greatest(coalesce(lim, 100), 1), 200);
$$;

revoke all on function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int
) from public, anon;
grant execute on function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int
) to authenticated;

-- ---------- export_my_data: now includes event_rsvps --------------------------------------
-- Redefined from 20261122120000_wristband_photos.sql (unchanged except the new key). Still
-- SECURITY DEFINER with search_path = '' and scoped to auth.uid().
create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'export_my_data: not signed in' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'exported_at', now(),
    'format', 'wristband-export-v1',
    'account', (
      select jsonb_build_object('user_id', u.id, 'email', u.email, 'created_at', u.created_at)
      from auth.users u where u.id = v_uid),
    'profile', (
      select jsonb_build_object(
        'username', p.username::text, 'display_name', p.display_name, 'city', p.city,
        'avatar_path', p.avatar_url, 'created_at', p.created_at)
      from public.profiles p where p.id = v_uid),
    'wristbands', coalesce((
      select jsonb_agg(jsonb_build_object(
        'serial', w.serial, 'event', e.name, 'venue', e.venue_name, 'city', e.venue_city,
        'date', e.starts_at, 'score', w.score, 'note', w.note, 'visibility', w.visibility,
        'logged_at', w.created_at) order by w.serial)
      from public.wristbands w join public.events e on e.id = w.event_id
      where w.user_id = v_uid), '[]'::jsonb),
    'saved_events', coalesce((
      select jsonb_agg(jsonb_build_object(
        'event', e.name, 'venue', e.venue_name, 'date', e.starts_at, 'saved_at', s.created_at)
        order by s.created_at)
      from public.saved_events s join public.events e on e.id = s.event_id
      where s.user_id = v_uid), '[]'::jsonb),
    'favourite_artists', coalesce((
      select jsonb_agg(f.artist_name order by f.created_at)
      from public.favourite_artists f where f.user_id = v_uid), '[]'::jsonb),
    'following', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', f.created_at)
        order by f.created_at)
      from public.follows f join public.profiles p on p.id = f.followee_id
      where f.follower_id = v_uid), '[]'::jsonb),
    'followers', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', f.created_at)
        order by f.created_at)
      from public.follows f join public.profiles p on p.id = f.follower_id
      where f.followee_id = v_uid), '[]'::jsonb),
    'blocked_accounts', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username::text, 'since', b.created_at)
        order by b.created_at)
      from public.blocks b join public.profiles p on p.id = b.blocked_id
      where b.blocker_id = v_uid), '[]'::jsonb),
    'reports_filed', coalesce((
      select jsonb_agg(jsonb_build_object('reason', r.reason, 'details', r.details,
        'status', r.status, 'filed_at', r.created_at) order by r.created_at)
      from public.reports r where r.reporter_id = v_uid), '[]'::jsonb),
    'show_requests', coalesce((
      select jsonb_agg(jsonb_build_object('query', q.query, 'status', q.status,
        'requested_at', q.created_at) order by q.created_at)
      from public.event_requests q where q.user_id = v_uid), '[]'::jsonb),
    'push_devices', coalesce((
      select count(*) from public.push_tokens t where t.user_id = v_uid), 0),
    'wristband_photos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'wristband_serial', w.serial, 'position', p.position, 'path', p.path,
        'added_at', p.created_at) order by w.serial, p.position)
      from public.wristband_photos p join public.wristbands w on w.id = p.wristband_id
      where p.owner_id = v_uid), '[]'::jsonb),
    'event_rsvps', coalesce((
      select jsonb_agg(jsonb_build_object(
        'event', e.name, 'venue', e.venue_name, 'date', e.starts_at, 'status', r.status,
        'since', r.created_at) order by r.created_at)
      from public.event_rsvps r join public.events e on e.id = r.event_id
      where r.user_id = v_uid), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.export_my_data() from public;
revoke execute on function public.export_my_data() from anon;
grant execute on function public.export_my_data() to authenticated;
