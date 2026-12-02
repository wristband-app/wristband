-- Explore search suggestions (#171) and past events on Explore (#173).
--
--   explore_search(...)  events from anywhere that match the map search: upcoming first, nearest to
--                        the point first, then past ones, most recent first.
--   explore_events(...)  redefined from 20261201120000_explore_data.sql (same signature, grants and
--                        behaviour) with one change: with a date window (from_ts or to_ts) it returns
--                        every event overlapping the window, past or upcoming. Without one it is
--                        still upcoming-only.
--
-- Same row shape as explore_events so the client reuses its decoder. Additive only.
-- ESCAPING AND THE name / venue / artist MATCHING ARE COPIED FROM explore_events (20261201120000_explore_data.sql);
-- keep them in sync. Unlike explore_events there is no category-prefix match (it can't use an index). Not extracted into a helper: a SQL function with SET search_path is never inlined, so a
-- per-row helper would run ~200k times per call and hide the predicate from the planner.
--
-- Named explore_search, not an overload of search_events: search_events('crim') is called
-- positionally (Feed search, rls_guard.sql) and an overload with defaults would be ambiguous.
-- Every text arm of explore_search is a trigram-indexable ILIKE, so the planner can BitmapOr the three
-- GIN indexes (name and venue_name already have one). Clients send 3+ characters: shorter patterns
-- can't use a trigram index.
create index if not exists events_artist_name_trgm_idx
  on public.events using gin (artist_name gin_trgm_ops);

create or replace function public.explore_search(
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
    x.image_url, x.thumb_url, x.artist_name, x.is_new,
    x.friends_going, x.friends_going_count, x.friends_interested_count,
    x.distance_m, x.my_status, x.saved
  from enriched x
  order by x.is_past,
           case when not x.is_past then x.knn end asc nulls last,
           case when x.is_past then x.starts_at end desc,
           x.starts_at, x.id;
$$;

revoke all on function public.explore_search(text, text[], timestamptz, timestamptz, double precision, double precision, int)
  from public, anon;
grant execute on function public.explore_search(text, text[], timestamptz, timestamptz, double precision, double precision, int)
  to authenticated;

-- ---------- explore_events: a date window may reach into the past (#173) ----------------------
-- Redefined from 20261201120000_explore_data.sql. Same signature, SECURITY INVOKER, empty search_path
-- and grants. The base CTE's "upcoming" line now applies only when neither bound is given.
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
      -- Upcoming only, unless a date window is given: then the window alone decides (#173).
      and (from_ts is not null or to_ts is not null
           or coalesce(e.ends_at, e.starts_at + interval '4 hours') > now())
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
