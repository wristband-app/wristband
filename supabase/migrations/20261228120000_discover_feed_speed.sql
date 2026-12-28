-- discover_feed read, block-checked and sorted every wristband to return 50 posts. Take the
-- newest visible community posts from an index first, so is_blocked_with() (RLS, once per row)
-- runs on about a page of rows. Same signature, rows, order and grants.
create index wristbands_created_idx on public.wristbands (created_at desc, id desc);

-- DF-4. Both branches run under the viewer's RLS. The artist timestamp must be
-- computed before the cursor check, or older logs would repeat an artist post.
create or replace function public.discover_feed(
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
  with community as (
    -- Constant limit: the function's plan can't see p_limit, and 50 is its cap.
    select w.id, false as is_artist, w.created_at, w.event_id
      from public.wristbands w
     where w.user_id <> (select auth.uid())
       and w.created_at <= coalesce(p_time, 'infinity')
       and (p_time is null or (w.created_at, w.id, false) < (p_time, p_id, p_artist))
     order by w.created_at desc, w.id desc
     limit 50
  ), artist as (
    select w.event_id as id, true as is_artist, max(w.created_at) as created_at, w.event_id
      from public.wristbands w
      join public.events e on e.id = w.event_id
     where w.visibility = 'everyone'
       and lower(e.artist_name) in (
         select lower(f.artist_name) from public.favourite_artists f
          where f.user_id = (select auth.uid())
       )
     group by w.event_id
  ), page as materialized (
    select s.* from (select * from community union all select * from artist) s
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
