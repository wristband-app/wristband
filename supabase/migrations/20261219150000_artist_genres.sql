-- Wikidata P136 labels belong to the artist, independent of which event supplied a photo.
alter table public.artists
  add column genres text[] not null default '{}',
  add column genres_checked_at timestamptz;

-- Keep the entire photo batch. Fill a separate lane for artists with photos or a recent photo miss.
create function public.artist_metadata_queue(p_limit int default 50)
returns table (id uuid, name text, genres_only boolean)
language sql volatile security definer set search_path = ''
as $$
  with photos as materialized (
    select * from public.artist_photo_queue(p_limit)
  ), extra as (
    select a.id, a.name from public.artists a
     where (a.genres_checked_at is null or a.genres_checked_at < now() - interval '90 days')
       and not exists (select from photos p where p.id = a.id)
     order by a.genres_checked_at nulls first, a.id
     limit 10
  )
  select p.id, p.name, false from photos p
  union all
  select e.id, e.name, true from extra e;
$$;

create function public.artist_metadata_save(p_rows jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform public.artist_photo_save((
    select coalesce(jsonb_agg(r), '[]'::jsonb)
    from jsonb_array_elements(p_rows) r
    where not coalesce((r->>'genres_only')::boolean, false)
  ));

  update public.artists a
     set genres = coalesce(r.genres, '{}'::text[]), genres_checked_at = now()
    from jsonb_to_recordset(p_rows) as r(id uuid, genres text[])
   where a.id = r.id;
end;
$$;

revoke all on function public.artist_metadata_queue(int), public.artist_metadata_save(jsonb) from public, anon, authenticated;
grant execute on function public.artist_metadata_queue(int), public.artist_metadata_save(jsonb) to service_role;
