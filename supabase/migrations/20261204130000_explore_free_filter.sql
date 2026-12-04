-- Explore "Free" quick chip (#184): explore_events gains free_only (default false).
-- When true, only events with price_min_cents = 0 are returned; a null price is not free.
-- A new parameter needs a new signature, so the 12-argument function is dropped and recreated with
-- the same body, SECURITY INVOKER, empty search_path and authenticated-only grants as in
-- 20261202120000_explore_search.sql. The client sends free_only only when Free is on, so an older
-- database keeps serving normal Explore.
drop function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int
);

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
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int, boolean
) from public, anon;
grant execute on function public.explore_events(
  double precision, double precision, double precision, double precision,
  text[], timestamptz, timestamptz, text, text, double precision, double precision, int, boolean
) to authenticated;
