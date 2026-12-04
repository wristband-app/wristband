-- Photo credits for Explore (artist photos from Wikimedia Commons, 20261205120000_artist_photos.sql).
-- explore_events and explore_search gain image_credit / image_credit_url, looked up when read: a credit is
-- returned when the event's image equals its artist's image (a unique name_key probe, at most 500 per call).
-- Licence guard: a Wikimedia-hosted image with no matching credit (a past SeatGeek copy whose artist later
-- switched to Ticketmaster, or a wrong photo removed by hand) comes back as null image_url / thumb_url.
-- The return shape changes, so both functions are dropped and recreated with the same bodies, SECURITY
-- INVOKER, empty search_path and authenticated-only grants as before (20261204130000 and 20261202120000).
-- Old app builds ignore the extra keys.
drop function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int, boolean
);
drop function public.explore_search(text, text[], timestamptz, timestamptz, double precision, double precision, int);

create function public.explore_events(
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
  lim       int default 100,
  free_only boolean default false
)
returns table (
  id uuid, name text, category text, venue_name text, venue_city text,
  lat double precision, lng double precision,
  starts_at timestamptz, doors_at timestamptz, ends_at timestamptz,
  price_min_cents int, price_currency text, ticket_url text,
  image_url text, thumb_url text, artist_name text, is_new boolean,
  friends_going jsonb, friends_going_count int, friends_interested_count int,
  distance_m double precision, my_status text, saved boolean,
  image_credit text, image_credit_url text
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
      -- Upcoming only, unless a date window is given: then the window alone decides (#173).
      and (from_ts is not null or to_ts is not null
           or coalesce(e.ends_at, e.starts_at + interval '4 hours') > now())
      -- Overlap with the window, using the same likely end as the "upcoming" line above, so
      -- from_ts = now() keeps a show that started this evening (no end time) like a null from_ts does.
      and (from_ts is null or coalesce(e.ends_at, e.starts_at + interval '4 hours') >= from_ts)
      and (to_ts is null or e.starts_at < to_ts)
      and (categories is null or cardinality(categories) = 0
           or coalesce(e.category, 'concert') = any (categories))
      -- Free means a known price of 0. A null price is unknown, not free.
      and (not coalesce(free_only, false) or e.price_min_cents = 0)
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
    case when ac.image_credit is null and x.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/' then null else x.image_url end as image_url,
    case when ac.image_credit is null and x.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/' then null else x.thumb_url end as thumb_url,
    x.artist_name, x.is_new,
    x.friends_going, x.friends_going_count, x.friends_interested_count,
    x.distance_m, x.my_status, x.saved, ac.image_credit, ac.image_credit_url
  from enriched x
  left join lateral (select a.image_credit, a.image_credit_url from public.artists a
                      where a.name_key = lower(x.artist_name) and a.image_url = x.image_url) ac on true
  order by
    case when sort = 'closest' then x.distance_m end asc nulls last,
    case when sort = 'friends' then x.friends_going_count end desc,
    x.starts_at, x.id
  limit least(greatest(coalesce(lim, 100), 1), 200);
$$;

revoke all on function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int, boolean
) from public, anon;
grant execute on function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int, boolean
) to authenticated;

create function public.explore_search(
  q          text,
  categories text[]           default null,
  from_ts    timestamptz      default null,
  to_ts      timestamptz      default null,
  near_lng   double precision default null,
  near_lat   double precision default null,
  lim        int              default 5
)
returns table (
  id uuid, name text, category text, venue_name text, venue_city text,
  lat double precision, lng double precision,
  starts_at timestamptz, doors_at timestamptz, ends_at timestamptz,
  price_min_cents int, price_currency text, ticket_url text,
  image_url text, thumb_url text, artist_name text, is_new boolean,
  friends_going jsonb, friends_going_count int, friends_interested_count int,
  distance_m double precision, my_status text, saved boolean,
  image_credit text, image_credit_url text
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select
      auth.uid() as uid,
      case when near_lng is not null and near_lat is not null
           then extensions.st_setsrid(extensions.st_makepoint(near_lng, near_lat), 4326)::extensions.geography
      end as point
  ),
  -- The ILIKE patterns are built straight from q (not from a joined CTE column), so the planner sees
  -- a constant per call and can BitmapOr the trigram indexes.
  -- MATERIALIZED on purpose: filter in one pass, then rank the (few) hits by distance. Inlined, the
  -- planner may walk events_location_gist nearest-first and test every row for a rare term.
  hits as materialized (
    select e.id, e.location, e.starts_at,
           coalesce(e.ends_at, e.starts_at + interval '4 hours') <= now() as is_past
    from public.events e
    where nullif(btrim(q), '') is not null    -- blank q: no rows (unlike explore_events, where it means "no filter")
      and e.location is not null              -- a suggestion must be placeable on the map
      -- no "upcoming" line: past events are suggestions too, ranked after the upcoming ones
      and (from_ts is null or coalesce(e.ends_at, e.starts_at + interval '4 hours') >= from_ts)
      and (to_ts is null or e.starts_at < to_ts)
      and (categories is null or cardinality(categories) = 0
           or coalesce(e.category, 'concert') = any (categories))
      and (e.name ilike '%' || replace(replace(replace(btrim(q), '\', '\\'), '%', '\%'), '_', '\_') || '%'
           or e.venue_name ilike '%' || replace(replace(replace(btrim(q), '\', '\\'), '%', '\%'), '_', '\_') || '%'
           or e.artist_name ilike '%' || replace(replace(replace(btrim(q), '\', '\\'), '%', '\%'), '_', '\_') || '%')  -- no category-prefix arm: every arm must be trigram-indexable
  ),
  ranked as (
    select h.id, h.is_past, h.location operator(extensions.<->) me.point as knn
    from hits h, me
    order by h.is_past,
             case when not h.is_past then h.location operator(extensions.<->) me.point end asc nulls last,
             case when h.is_past then h.starts_at end desc,
             h.starts_at, h.id
    limit least(greatest(coalesce(lim, 5), 1), 20)
  ),
  base as (
    select e.*, r.knn, r.is_past from ranked r join public.events e on e.id = r.id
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
               where s.event_id = b.id and s.user_id = me.uid) as saved,
      b.knn, b.is_past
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
    case when ac.image_credit is null and x.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/' then null else x.image_url end as image_url,
    case when ac.image_credit is null and x.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/' then null else x.thumb_url end as thumb_url,
    x.artist_name, x.is_new,
    x.friends_going, x.friends_going_count, x.friends_interested_count,
    x.distance_m, x.my_status, x.saved, ac.image_credit, ac.image_credit_url
  from enriched x
  left join lateral (select a.image_credit, a.image_credit_url from public.artists a
                      where a.name_key = lower(x.artist_name) and a.image_url = x.image_url) ac on true
  order by x.is_past,
           case when not x.is_past then x.knn end asc nulls last,
           case when x.is_past then x.starts_at end desc,
           x.starts_at, x.id;
$$;

revoke all on function public.explore_search(text, text[], timestamptz, timestamptz, double precision, double precision, int)
  from public, anon;
grant execute on function public.explore_search(text, text[], timestamptz, timestamptz, double precision, double precision, int)
  to authenticated;
