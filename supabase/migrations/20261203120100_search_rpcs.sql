-- F-SEARCH slice 1 (#177): the three read RPCs behind map search. Additive; search_events (Feed) and
-- explore_* are untouched. All SECURITY INVOKER with an empty search_path, executable by
-- authenticated only. Extension calls are schema-qualified: pg_trgm lives in public (checked by
-- 20261203120000_artists.sql), PostGIS in extensions.
--
-- Artists are matched to events by name, not by a column: lower(e.artist_name) = artists.name_key
-- (events_artist_name_lower_idx). See 20261203120000_artists.sql.
--
-- Conventions shared by the three functions:
--   upcoming  coalesce(ends_at, starts_at + 4 h) > now(), like explore_events. Where an index can help
--             a sargable "starts_at > now() - 30 days" prefilter goes with it.
--   day       coalesce(local_date, UTC date of starts_at): "one row per date" is per artist per day.
--   300 km    the literal 300000 metres, the Near-me radius from the search spec.
--   friends   people the caller follows, seen only through the wristbands and profiles RLS (which
--             enforces visibility and blocks). Friends' favourite_artists stay private.
--   escaping  copied from explore_search: \, % and _ are escaped and the patterns are built straight
--             from q (not from a joined CTE column) so the planner sees a per-call constant.

-- ---------- search_suggest: mixed typeahead (artist, show, venue) ---------------------------------
-- Input: btrim(q) under 2 characters gives no rows; with 2 characters only prefix and word-prefix
-- arms run, from 3 the substring (and, for artists, fuzzy) arms join. lim is clamped to 1..20.
-- Ranking: tier (0 prefix, 1 word prefix, 2 substring/fuzzy), then kind (artist, show, venue), then
-- near venues, then inside a prefix tier popularity and inside the fuzzy tier similarity.
-- Popularity: artist = its shows, show = visible wristbands that day, venue = its shows.
-- Shows: past ones logged by me or someone I follow, plus upcoming ones within 300 km of the anchor
-- (none without an anchor). One row per artist per day.
create or replace function public.search_suggest(
  q        text,
  lim      int              default 5,
  kinds    text[]           default null,
  near_lng double precision default null,
  near_lat double precision default null
)
returns table (
  kind text, id uuid, title text, meta text, artist_id uuid,
  image_url text, thumb_url text,
  starts_at timestamptz, day date, is_past boolean,
  venue_name text, city text, lat double precision, lng double precision,
  on_tour boolean, following boolean, my_score smallint
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select auth.uid() as uid,
           public.search_anchor(near_lng, near_lat) as anchor,
           least(greatest(coalesce(lim, 5), 1), 20) as n
  ),
  -- Prefix tiers rank by popularity BEFORE the 200 cap, so a popular "da..." artist is never cut.
  -- Cost: one index-only count on events_artist_name_lower_idx per prefix match (about 2.7k for 'the',
  -- 170 for 'dan'); substring and fuzzy rows skip it and rank by similarity.
  art as materialized (
    select x.k, x.tier, x.sim
    from (
      select y.k, y.tier, y.sim,
             case when y.tier < 2 then (select count(*) from public.events e where lower(e.artist_name) = y.k) end as pop
      from (
        select a.name_key as k,
               case when a.name_key like replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 0 when a.name_key like '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 1 else 2 end as tier,
               public.similarity(a.name_key, lower(btrim(q))) as sim
        from public.artists a
        where char_length(coalesce(btrim(q), '')) >= 2 and (kinds is null or cardinality(kinds) = 0 or 'artist' = any (kinds))
          and (a.name_key like replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
               or a.name_key like '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
               or (char_length(btrim(q)) >= 3
                   and (a.name_key like '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                        or a.name_key operator(public.%) lower(btrim(q)))))
      ) y
    ) x
    order by x.tier, x.pop desc nulls last, x.sim desc, x.k
    limit 200
  ),
  past_hit as (
    select e.id, lower(e.artist_name) as k, e.venue_name, e.venue_city, e.venue_lat, e.venue_lng,
           e.starts_at, e.source, e.created_at, true as is_past,
           coalesce(e.local_date, (e.starts_at at time zone 'UTC')::date) as day,
           1 as wb, (w.user_id = me.uid) as mine,
           case when w.user_id = me.uid then w.score end as score
    from public.events e
    join public.wristbands w on w.event_id = e.id
    cross join me
    where char_length(coalesce(btrim(q), '')) >= 2 and (kinds is null or cardinality(kinds) = 0 or 'show' = any (kinds))
      and e.artist_name is not null
      and coalesce(e.ends_at, e.starts_at + interval '4 hours') <= now()
      and (w.user_id = me.uid
           or exists (select 1 from public.follows f
                      where f.follower_id = me.uid and f.followee_id = w.user_id))
      and ((e.artist_name ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.artist_name ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.artist_name ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'))
           or (e.venue_name ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.venue_name ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.venue_name ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'))
           or (e.venue_city ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.venue_city ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.venue_city ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%')))
  ),
  up_hit as (
    select e.id, lower(e.artist_name) as k, e.venue_name, e.venue_city, e.venue_lat, e.venue_lng,
           e.starts_at, e.source, e.created_at, false as is_past,
           coalesce(e.local_date, (e.starts_at at time zone 'UTC')::date) as day,
           0 as wb, false as mine, null::smallint as score
    from public.events e
    cross join me
    where char_length(coalesce(btrim(q), '')) >= 2 and (kinds is null or cardinality(kinds) = 0 or 'show' = any (kinds))
      and me.anchor is not null
      and e.artist_name is not null
      and e.starts_at > now() - interval '30 days'
      and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()
      and extensions.st_dwithin(e.location, me.anchor, 300000)   -- Near-me radius
      and ((e.artist_name ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.artist_name ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.artist_name ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'))
           or (e.venue_name ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.venue_name ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.venue_name ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'))
           or (e.venue_city ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.venue_city ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.venue_city ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%')))
  ),
  shows as (
    select distinct on (h.k, h.day) h.*
    from (
      select a.*,
             sum(a.wb) over (partition by a.k, a.day) as pop,
             max(a.score) over (partition by a.k, a.day) as my_best
      from (select * from past_hit union all select * from up_hit) a
    ) h
    order by h.k, h.day, h.mine desc,
             case h.source when 'ticketmaster' then 0 when 'seatgeek' then 1
                           when 'setlistfm' then 2 when 'musicbrainz' then 3 else 4 end,
             h.created_at, h.id
  ),
  ven as (
    select lower(e.venue_name) as vk,
           mode() within group (order by e.venue_name) as vname,
           mode() within group (order by e.venue_city) as vcity,
           avg(e.venue_lat) as lat, avg(e.venue_lng) as lng, count(*) as pop
    from public.events e
    where char_length(coalesce(btrim(q), '')) >= 2 and (kinds is null or cardinality(kinds) = 0 or 'venue' = any (kinds))
      and e.venue_lat is not null
      and (e.venue_name ilike replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' or e.venue_name ilike '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'
                 or (char_length(btrim(q)) >= 3 and e.venue_name ilike '%' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%'))
    group by lower(e.venue_name), lower(coalesce(e.venue_city, ''))
  ),
  cand as (
    select 'artist'::text as kind, 0 as kind_rank, null::uuid as ev_id, x.k as artist_key,
           null::text as title, null::timestamptz as starts_at, null::date as day, null::boolean as is_past,
           null::text as venue_name, null::text as city, null::double precision as lat, null::double precision as lng,
           null::smallint as my_score, x.tier, x.sim,
           (select count(*) from public.events e where lower(e.artist_name) = x.k) as pop,
           false as near_first
    from art x
    union all
    select 'show', 1, s.id, s.k, null, s.starts_at, s.day, s.is_past,
           s.venue_name, s.venue_city, s.venue_lat, s.venue_lng,
           s.my_best,
           case when s.k like replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 0 when s.k like '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 1 else 2 end,
           public.similarity(s.k, lower(btrim(q))), s.pop, false
    from shows s
    join public.artists sa on sa.name_key = s.k   -- inner: a show without an artist row can't get a null title
    union all
    select 'venue', 2, null, null, v.vname, null, null, null,
           v.vname, v.vcity, v.lat, v.lng, null,
           case when v.vk like replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 0 when v.vk like '% ' || replace(replace(replace(lower(btrim(q)), '\', '\\'), '%', '\%'), '_', '\_') || '%' then 1 else 2 end,
           public.similarity(v.vk, lower(btrim(q))), v.pop,
           coalesce(extensions.st_dwithin(
             extensions.st_setsrid(extensions.st_makepoint(v.lng, v.lat), 4326)::extensions.geography,
             me.anchor, 300000), false)
    from ven v cross join me
  ),
  ranked as (
    select r.*
    from (
      select c.*,
             row_number() over (
               order by c.tier, c.kind_rank, c.near_first desc,
                        case when c.tier < 2 then c.pop end desc nulls last,
                        c.sim desc, c.pop desc, coalesce(c.title, c.artist_key), c.ev_id) as rk
      from cand c
    ) r
    order by r.rk
    limit (select me.n from me)
  )
  select t.kind,
         case t.kind when 'artist' then a.id when 'show' then t.ev_id end,
         case t.kind when 'artist' then a.name
                     when 'show' then a.name || ' · ' || coalesce(t.city, t.venue_name)
                     else t.title end,
         case t.kind when 'artist' then 'Artist' || case when ot.v then ' · On tour' else '' end
                     when 'show' then t.venue_name || case when t.is_past then ' · Past show' else ' · Upcoming' end
                     else 'Venue' || coalesce(' · ' || t.city, '') end,
         a.id, a.image_url, a.thumb_url,
         t.starts_at, t.day, t.is_past, t.venue_name, t.city, t.lat, t.lng,
         ot.v,
         exists (select 1 from public.favourite_artists fa, me
                 where fa.user_id = me.uid and lower(fa.artist_name) = t.artist_key),
         t.my_score
  from ranked t
  left join public.artists a on a.name_key = t.artist_key
  cross join lateral (
    select exists (select 1 from public.events e
                   where lower(e.artist_name) = t.artist_key
                     and e.starts_at > now() - interval '30 days'
                     and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()) as v
  ) ot
  order by t.rk;
$$;

revoke all on function public.search_suggest(text, int, text[], double precision, double precision)
  from public, anon;
grant execute on function public.search_suggest(text, int, text[], double precision, double precision)
  to authenticated;

-- ---------- suggested_artists: Maya loves / Near you / On tour ------------------------------------
-- One reason per artist, highest priority wins: friend_loves (a person I follow scored it 8 or more,
-- top artist per friend; based on their visible wristbands because favourite_artists is private),
-- near_you (an upcoming date within 300 km), on_tour (an artist I follow or logged with any upcoming
-- date). on_tour in the output is the LIVE badge: any upcoming date, whatever the reason.
create or replace function public.suggested_artists(
  lim      int              default 10,
  near_lng double precision default null,
  near_lat double precision default null
)
returns table (
  artist_id uuid, name text, image_url text, thumb_url text,
  reason text, friend_id uuid, friend_name text, friend_username text,
  on_tour boolean, following boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select auth.uid() as uid, public.search_anchor(near_lng, near_lat) as anchor
  ),
  my_follows as (
    select distinct lower(fa.artist_name) as k
    from public.favourite_artists fa join me on fa.user_id = me.uid
  ),
  my_logged as (
    select distinct lower(e.artist_name) as k
    from me
    join public.wristbands w on w.user_id = me.uid
    join public.events e on e.id = w.event_id and e.artist_name is not null
  ),
  fl_raw as (
    select f.followee_id as friend_id, lower(e.artist_name) as k,
           max(w.score) as best, count(*) as n, max(w.created_at) as latest
    from me
    join public.follows f on f.follower_id = me.uid
    join public.wristbands w on w.user_id = f.followee_id        -- RLS: visibility and blocks
    join public.events e on e.id = w.event_id and e.artist_name is not null
    group by f.followee_id, lower(e.artist_name)
    having max(w.score) >= 8
  ),
  fl as (
    select distinct on (r.friend_id) r.*
    from fl_raw r
    order by r.friend_id, r.best desc, r.n desc, r.latest desc, r.k
  ),
  c_friend as (
    select fl.k, 1 as priority,
           row_number() over (order by fl.best desc, fl.latest desc, fl.k) as rn,
           fl.friend_id, coalesce(p.display_name, p.username::text) as friend_name,
           p.username::text as friend_username
    from fl
    join public.profiles p on p.id = fl.friend_id                 -- RLS hides blocked users
    where coalesce(p.display_name, p.username::text) is not null
  ),
  near_raw as (
    select lower(e.artist_name) as k, count(*) as cnt, min(e.starts_at) as soon
    from public.events e cross join me
    where me.anchor is not null
      and e.artist_name is not null
      and e.starts_at > now() - interval '30 days'
      and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()
      and extensions.st_dwithin(e.location, me.anchor, 300000)   -- Near-me radius
    group by lower(e.artist_name)
  ),
  c_near as (
    select y.k, 2 as priority, y.rn, null::uuid as friend_id, null::text as friend_name, null::text as friend_username
    from (
      select r.k,
             row_number() over (
               order by (mf.k is not null) desc, (ml.k is not null) desc,
                        (a.image_url is not null) desc, r.cnt desc, r.soon, r.k) as rn
      from near_raw r
      left join my_follows mf on mf.k = r.k
      left join my_logged ml on ml.k = r.k
      left join public.artists a on a.name_key = r.k
    ) y
    where y.rn <= 50
  ),
  c_tour as (
    select s.k, 3 as priority,
           row_number() over (order by min(e.starts_at), s.k) as rn,
           null::uuid as friend_id, null::text as friend_name, null::text as friend_username
    from (select k from my_follows union select k from my_logged) s
    join public.events e on lower(e.artist_name) = s.k
    where e.starts_at > now() - interval '30 days'
      and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()
    group by s.k
  ),
  best as (
    select distinct on (c.k) c.*
    from (select * from c_friend union all select * from c_near union all select * from c_tour) c
    order by c.k, c.priority, c.rn
  ),
  picked as (
    select b.*, a.id as aid, a.name as aname, a.image_url as aimage, a.thumb_url as athumb
    from best b
    join public.artists a on a.name_key = b.k
    order by b.priority, b.rn
    limit least(greatest(coalesce(lim, 10), 1), 20)
  )
  select p.aid, p.aname, p.aimage, p.athumb,
         case p.priority when 1 then 'friend_loves' when 2 then 'near_you' else 'on_tour' end,
         p.friend_id, p.friend_name, p.friend_username,
         exists (select 1 from public.events e
                 where lower(e.artist_name) = p.k
                   and e.starts_at > now() - interval '30 days'
                   and coalesce(e.ends_at, e.starts_at + interval '4 hours') > now()),
         exists (select 1 from my_follows mf where mf.k = p.k)
  from picked p
  order by p.priority, p.rn;
$$;

revoke all on function public.suggested_artists(int, double precision, double precision) from public, anon;
grant execute on function public.suggested_artists(int, double precision, double precision) to authenticated;

-- ---------- artist_shows: one row per date for an artist ------------------------------------------
-- Parameter names avoid clashes: artist (events has no such column but the old design called it
-- artist_id), show_year (events.year exists), period (when is reserved). Inside the body they are
-- always qualified as artist_shows.<param>. Unknown period or sort fall back to all / newest.
-- Collapses by (artist, day) only: robust to city and venue spelling; early and late shows on one
-- day, or two cities on one day, show as one row. The representative is the row I logged, else the
-- best source. my_score and friends_there cover the whole day. Capped at 500 rows.
create or replace function public.artist_shows(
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
  friends_there jsonb, friends_there_count int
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
           e.starts_at, e.venue_lat, e.venue_lng, e.location, e.source, e.created_at,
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
         coalesce(pd.top, '[]'::jsonb), coalesce(pd.n, 0)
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
