-- Upgrade explore_picks to also match the viewer's explicit genre_preferences
-- and Ticketmaster-tagged events.genres (in addition to followed artists,
-- logged artists rated >= 6, and shared artists.genres), and raise the cap to
-- 25 so Explore's "For you" filter can populate both the map and drawer.
create or replace function public.explore_picks(event_ids uuid[])
returns table (id uuid, reason text)
language sql stable security invoker
set search_path = ''
as $$
  with candidates as (
    select x.event_id, min(x.ordinality) as position
      from unnest(event_ids) with ordinality as x(event_id, ordinality)
     group by x.event_id
  ), own_logs as materialized (
    -- RLS also allows public and friends' logs. Only personal logs inform taste.
    select w.event_id, w.score from public.wristbands w
     where w.user_id = (select auth.uid())
  ), interests as materialized (
    select lower(f.artist_name) as artist_key, true as followed
      from public.favourite_artists f
     where f.user_id = (select auth.uid())
    union all
    select lower(e.artist_name), false
      from own_logs l join public.events e on e.id = l.event_id
     where l.score >= 6 and e.artist_name is not null
  ), seeds as (
    select i.artist_key, bool_or(i.followed) as followed
      from interests i group by i.artist_key
  ), genres as materialized (
    select distinct g.genre
      from (
        select unnest(a.genres) as genre
          from seeds s join public.artists a on a.name_key = s.artist_key
        union all
        select gp.genre
          from public.genre_preferences gp
         where gp.user_id = (select auth.uid())
      ) g
  )
  select e.id, case
           when s.followed then 'You follow ' || e.artist_name
           when s.artist_key is not null then 'You logged ' || e.artist_name
           else 'Matches your interest in ' || shared.genre
         end
    from candidates c
    join public.events e on e.id = c.event_id
    left join seeds s on s.artist_key = lower(e.artist_name)
    left join public.artists a on a.name_key = lower(e.artist_name)
    cross join lateral (
      select min(g.genre) as genre
        from genres g
       where g.genre = any(coalesce(a.genres, '{}'::text[]))
          or g.genre = any(e.genres)
    ) shared
   where e.starts_at > now() and coalesce(e.category, 'concert') = 'concert'
     and not exists (select from own_logs l where l.event_id = e.id)
     and (s.artist_key is not null or shared.genre is not null)
   order by case
              when s.followed then 0
              when s.artist_key is not null then 1
              else 2
            end,
            c.position
   limit 25;
$$;

revoke all on function public.explore_picks(uuid[]) from public, anon;
grant execute on function public.explore_picks(uuid[]) to authenticated;
