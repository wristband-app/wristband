-- DF-4. Both branches run under the viewer's RLS. The artist timestamp must be
-- computed before the cursor check, or older logs would repeat an artist post.
create function public.discover_feed(
  p_limit int,
  p_time timestamptz default null,
  p_id uuid default null,
  p_artist boolean default false
)
returns table (
  id uuid, is_artist boolean, created_at timestamptz, event jsonb,
  owner jsonb, score int, note text, average numeric, photos jsonb
)
language sql stable security invoker
set search_path = ''
as $$
  with posts as (
    select w.id, false as is_artist, w.created_at, w.event_id
      from public.wristbands w
     where w.user_id <> (select auth.uid())
    union all
    select w.event_id, true, max(w.created_at), w.event_id
      from public.wristbands w
      join public.events e on e.id = w.event_id
     where w.visibility = 'everyone'
       and exists (
         select from public.favourite_artists f
          where f.user_id = (select auth.uid())
            and lower(f.artist_name) = lower(e.artist_name)
       )
     group by w.event_id
  ), page as materialized (
    select s.* from posts s
     where p_time is null
        or (s.created_at, s.id, s.is_artist) < (p_time, p_id, p_artist)
     order by s.created_at desc, s.id desc, s.is_artist desc
     limit least(greatest(coalesce(p_limit, 50), 1), 50)
  )
  select s.id, s.is_artist, s.created_at,
         jsonb_build_object(
           'id', e.id, 'name', e.name, 'venue_name', e.venue_name, 'venue_city', e.venue_city,
           'starts_at', e.starts_at, 'year', e.year, 'source', e.source, 'source_id', e.source_id,
           'source_url', e.source_url, 'artist_name', e.artist_name, 'tour_name', e.tour_name
         ),
         case when not s.is_artist then jsonb_build_object(
           'id', p.id, 'username', p.username, 'display_name', p.display_name, 'avatar_url', p.avatar_url
         ) end,
         w.score::int, case when not w.note_hidden then w.note end,
         case when s.is_artist then (
           select r.avg from public.event_score(s.event_id) r where r.count >= 3
         ) end,
         coalesce((
           select jsonb_agg(jsonb_build_object(
             'id', ph.id, 'wristband_id', ph.wristband_id, 'path', ph.path, 'position', ph.position
           ) order by ph.logged desc, ph.wristband_id desc, ph.position)
           from (
             select pic.id, pic.wristband_id, pic.path, pic.position, b.created_at as logged
               from public.wristbands b
               join public.wristband_photos pic on pic.wristband_id = b.id
              where b.event_id = s.event_id
                and ((s.is_artist and b.visibility = 'everyone') or b.id = w.id)
              order by b.created_at desc, b.id desc, pic.position
              limit 4
           ) ph
         ), '[]'::jsonb)
    from page s
    join public.events e on e.id = s.event_id
    left join public.wristbands w on not s.is_artist and w.id = s.id
    left join public.profiles p on p.id = w.user_id
   order by s.created_at desc, s.id desc, s.is_artist desc;
$$;

revoke all on function public.discover_feed(int, timestamptz, uuid, boolean) from public, anon;
grant execute on function public.discover_feed(int, timestamptz, uuid, boolean) to authenticated;
