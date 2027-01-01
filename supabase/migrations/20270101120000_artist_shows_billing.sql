-- artist_shows also returns the tour and the category, so a date can read "Artist - Tour" or
-- "Artist at Festival". Otherwise the same function as 20261203120100_search_rpcs.sql. A new column
-- changes the return type, which needs a drop. Apps that don't know the columns ignore them.
drop function public.artist_shows(uuid, int, text, boolean, text, double precision, double precision);

create function public.artist_shows(
  artist    uuid,
  show_year int              default null,
  period    text             default 'all',
  near      boolean          default false,
  sort      text             default 'newest',
  near_lng  double precision default null,
  near_lat  double precision default null
)
returns table (
  event_id uuid, name text, venue_name text, city text, region text, country text,
  starts_at timestamptz, day date, is_past boolean,
  lat double precision, lng double precision, distance_m double precision,
  my_score smallint, my_wristband_id uuid,
  friends_there jsonb, friends_there_count int,
  tour_name text, category text
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select auth.uid() as uid, public.search_anchor(near_lng, near_lat) as anchor
  ),
  ev as (
    select e.id, e.name, e.venue_name, e.venue_city, e.venue_region, e.venue_country,
           e.starts_at, e.venue_lat, e.venue_lng, e.location, e.source, e.created_at, e.tour_name, e.category,
           coalesce(e.local_date, (e.starts_at at time zone 'UTC')::date) as day,
           coalesce(e.ends_at, e.starts_at + interval '4 hours') <= now() as past
    from public.artists a
    join public.events e on lower(e.artist_name) = a.name_key
    where a.id = artist_shows.artist
  ),
  mine as (   -- my wristbands on any row of each day (one per event by wristbands_user_event_key)
    select ev.day, w.id, w.score, w.event_id,
           row_number() over (partition by ev.day order by w.created_at desc, w.id) as nth
    from ev
    join public.wristbands w on w.event_id = ev.id
    join me on w.user_id = me.uid
  ),
  pals as (   -- people I follow whose wristband on that day I can see (RLS: visibility and blocks)
    select ev.day, w.user_id, max(w.created_at) as at
    from ev
    join public.wristbands w on w.event_id = ev.id
    join me on w.user_id <> me.uid
    join public.follows f on f.follower_id = me.uid and f.followee_id = w.user_id
    group by ev.day, w.user_id
  ),
  pals_by_day as (
    select x.day, count(*)::int as n,
           jsonb_agg(x.obj order by x.at desc) filter (where x.nth <= 2) as top
    from (
      select pa.day, pa.at,
             row_number() over (partition by pa.day order by pa.at desc, pa.user_id) as nth,
             jsonb_build_object('id', p.id, 'username', p.username::text,
                                'display_name', p.display_name, 'avatar_url', p.avatar_url) as obj
      from pals pa join public.profiles p on p.id = pa.user_id     -- profiles RLS hides blocked users
    ) x
    group by x.day
  ),
  rep as (    -- ONE ROW PER DATE
    select distinct on (ev.day) ev.*
    from ev
    left join mine m on m.event_id = ev.id
    order by ev.day,
             coalesce(m.nth = 1, false) desc,                      -- the row I logged (the one my_score comes from)
             case ev.source when 'ticketmaster' then 0 when 'seatgeek' then 1
                            when 'setlistfm' then 2 when 'musicbrainz' then 3 else 4 end,
             (ev.venue_lat is not null) desc,                      -- placeable on the map
             ev.created_at, ev.id
  )
  select r.id, r.name, r.venue_name, r.venue_city, r.venue_region, r.venue_country,
         r.starts_at, r.day, r.past, r.venue_lat, r.venue_lng,
         case when me.anchor is not null then extensions.st_distance(r.location, me.anchor) end,
         m.score, m.id,
         coalesce(pd.top, '[]'::jsonb), coalesce(pd.n, 0),
         r.tour_name, r.category
  from rep r
  cross join me
  left join mine m on m.day = r.day and m.nth = 1
  left join pals_by_day pd on pd.day = r.day
  where (artist_shows.show_year is null or extract(year from r.day)::int = artist_shows.show_year)
    and (coalesce(artist_shows.period, 'all') not in ('upcoming', 'past')
         or (artist_shows.period = 'upcoming' and not r.past)
         or (artist_shows.period = 'past' and r.past))
    and (not coalesce(artist_shows.near, false)
         or (me.anchor is not null and extensions.st_dwithin(r.location, me.anchor, 300000)))   -- Near-me radius
  order by
    case when artist_shows.sort = 'closest' then extensions.st_distance(r.location, me.anchor) end asc nulls last,
    case when artist_shows.sort = 'oldest' then r.day end asc,
    r.day desc, r.starts_at desc, r.id
  limit 500;
$$;

revoke all on function public.artist_shows(uuid, int, text, boolean, text, double precision, double precision)
  from public, anon;
grant execute on function public.artist_shows(uuid, int, text, boolean, text, double precision, double precision)
  to authenticated;
