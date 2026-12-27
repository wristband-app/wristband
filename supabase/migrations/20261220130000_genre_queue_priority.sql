-- Genre refresh queue: fill the whole 50-artist run (the photo lane is usually empty now) and check
-- the artists that drive Explore "For you" first: followed by anyone, then playing an upcoming show.
-- explore_picks reads artists.genres for both taste seeds and an event's own artist, so these two
-- groups are what make picks appear.
create or replace function public.artist_metadata_queue(p_limit int default 50)
returns table (id uuid, name text, genres_only boolean)
language sql volatile security definer set search_path = ''
as $$
  with photos as materialized (
    select * from public.artist_photo_queue(p_limit)
  ), followed as materialized (
    select distinct lower(f.artist_name) as k from public.favourite_artists f
  ), upcoming as materialized (
    select distinct lower(e.artist_name) as k
      from public.events e
     where e.artist_name is not null and e.starts_at > now()
  ), extra as (
    select a.id, a.name,
           row_number() over (
             order by (fo.k is not null) desc, (u.k is not null) desc, a.genres_checked_at nulls first, a.id
           ) as rn
      from public.artists a
      left join followed fo on fo.k = a.name_key
      left join upcoming u on u.k = a.name_key
     where (a.genres_checked_at is null or a.genres_checked_at < now() - interval '90 days')
       and not exists (select from photos p where p.id = a.id)
  )
  select p.id, p.name, false from photos p
  union all
  select e.id, e.name, true from extra e
   where e.rn <= least(greatest(coalesce(p_limit, 50), 1), 50) - (select count(*) from photos);
$$;

revoke all on function public.artist_metadata_queue(int) from public, anon, authenticated;
grant execute on function public.artist_metadata_queue(int) to service_role;
