-- Fix #185: search_suggest counted artist popularity twice (art for tiers 0-1, then again in cand for
-- every artist) and misdescribed the count as index-only. Same signature, ranking and limits; cand
-- reuses art's pop and only counts for tier 2, where the old output still needed it as a tiebreak.
-- Replaces the function from 20261203120100_search_rpcs.sql.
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
  -- Cost: one count per prefix match via events_artist_name_lower_idx (an expression index, so each count
  -- also reads heap rows; about 27 ms for 2.7k lookups on 'the'); substring and fuzzy rows skip it in
  -- art and rank by similarity. pop is passed out to cand, which only counts again for tier 2.
  art as materialized (
    select x.k, x.tier, x.sim, x.pop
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
           coalesce(x.pop, (select count(*) from public.events e where lower(e.artist_name) = x.k)) as pop,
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
