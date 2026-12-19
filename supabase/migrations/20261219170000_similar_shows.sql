-- Match the artist page's Near me radius and profile-city fallback. Keep only
-- the next local concert per artist before counting catalog appearances.
create function public.similar_shows(
  artist uuid,
  near_lng double precision default null,
  near_lat double precision default null
)
returns table (
  id uuid, artist_name text, venue_name text, venue_city text,
  local_date date, shared_genre text
)
language sql stable security invoker
set search_path = ''
as $$
  with target as materialized (
    select a.id, a.genres, public.search_anchor(near_lng, near_lat) as anchor
      from public.artists a
     where a.id = similar_shows.artist and cardinality(a.genres) > 0
  ), concerts as (
    select distinct on (a.id)
           a.name_key, a.name, a.genres, e.id, e.venue_name, e.venue_city, e.starts_at,
           coalesce(e.local_date, (e.starts_at at time zone 'UTC')::date) as day
      from target t
      join public.events e on extensions.st_dwithin(e.location, t.anchor, 300000)
      join public.artists a on a.name_key = lower(e.artist_name)
     where t.anchor is not null and e.starts_at > now()
       and coalesce(e.category, 'concert') = 'concert' and a.id <> t.id and a.genres && t.genres
     order by a.id, e.starts_at, e.id
  )
  select c.id, c.name, c.venue_name, c.venue_city, c.day, overlap.genre
    from concerts c cross join target t
    cross join lateral (
      select count(distinct g) as matches, min(g) as genre
        from unnest(c.genres) g where g = any(t.genres)
    ) overlap
   order by overlap.matches desc,
            (select count(*) from public.events e where lower(e.artist_name) = c.name_key) desc,
            c.starts_at, c.id
   limit 3;
$$;

revoke all on function public.similar_shows(uuid, double precision, double precision) from public, anon;
grant execute on function public.similar_shows(uuid, double precision, double precision) to authenticated;
