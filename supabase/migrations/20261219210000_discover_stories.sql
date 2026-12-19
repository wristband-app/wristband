-- One story per show. The caller supplies their selected labels, never a viewer ID.
create function public.discover_stories(p_genres text[])
returns table (event jsonb, photos jsonb)
language sql stable security invoker
set search_path = ''
as $$
  select jsonb_build_object(
           'id', e.id, 'name', e.name, 'venue_name', e.venue_name, 'venue_city', e.venue_city,
           'starts_at', e.starts_at, 'year', e.year, 'source', e.source, 'source_id', e.source_id,
           'source_url', e.source_url, 'artist_name', e.artist_name, 'tour_name', e.tour_name
         ), story.photos
    from public.events e
    cross join lateral (
      select jsonb_agg(jsonb_build_object(
               'id', p.id, 'wristband_id', p.wristband_id, 'path', p.path, 'position', p.position
             ) order by p.logged desc, p.wristband_id desc, p.position) as photos
        from (
          select pic.id, pic.wristband_id, pic.path, pic.position, w.created_at as logged
            from public.wristbands w
            join public.wristband_photos pic on pic.wristband_id = w.id
           where w.event_id = e.id and w.visibility = 'everyone'
           order by w.created_at desc, w.id desc, pic.position
           limit 4
        ) p
      having count(*) > 0
    ) story
   where e.starts_at between now() - interval '7 days' and now()
     and e.genres && p_genres
   order by e.starts_at desc, e.id desc
   limit 12;
$$;

revoke all on function public.discover_stories(text[]) from public, anon;
grant execute on function public.discover_stories(text[]) to authenticated;
