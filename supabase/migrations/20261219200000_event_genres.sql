-- Existing shows acquire genres on the next Ticketmaster import.
alter table public.events add column genres text[] not null default '{}';

-- Preserve the 20261201120000 ingest contract, including same-show merges.
create or replace function public.ingest_events(p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r          jsonb;
  v_id       uuid;
  v_source   text;
  v_sid      text;
  v_name     text;
  v_venue    text;
  v_city     text;
  v_region   text;
  v_country  text;
  v_artist   text;
  v_tour     text;
  v_url      text;
  v_starts   timestamptz;
  v_local    date;
  v_lat      double precision;
  v_lng      double precision;
  v_category text;
  v_genres   text[];
  v_ends     timestamptz;
  v_price    int;
  v_currency text;
  v_image    text;
  v_thumb    text;
  v_inserted int := 0;
  v_updated  int := 0;
  v_merged   int := 0;
  v_skipped  int := 0;
begin
  if jsonb_typeof(p_rows) <> 'array' then
    raise exception 'ingest_events: expected a JSON array' using errcode = '22023';
  end if;

  for r in select value from jsonb_array_elements(p_rows) loop
    begin
      v_source  := nullif(btrim(r ->> 'source'), '');
      v_sid     := left(nullif(btrim(r ->> 'source_id'), ''), 200);
      v_name    := left(nullif(btrim(regexp_replace(r ->> 'name', '[[:cntrl:]]', '', 'g')), ''), 200);
      v_venue   := left(nullif(btrim(regexp_replace(r ->> 'venue_name', '[[:cntrl:]]', '', 'g')), ''), 200);
      v_city    := left(nullif(btrim(r ->> 'venue_city'), ''), 120);
      v_region  := left(nullif(btrim(r ->> 'venue_region'), ''), 80);
      v_country := upper(nullif(btrim(r ->> 'venue_country'), ''));
      v_artist  := btrim(left(nullif(btrim(regexp_replace(r ->> 'artist_name', '[[:cntrl:]]', '', 'g')), ''), 100));
      v_tour    := btrim(left(nullif(btrim(regexp_replace(r ->> 'tour_name', '[[:cntrl:]]', '', 'g')), ''), 100));
      v_url     := nullif(r ->> 'source_url', '');
      v_starts  := (r ->> 'starts_at')::timestamptz;
      v_local   := nullif(r ->> 'local_date', '')::date;
      v_lat     := nullif(r ->> 'venue_lat', '')::double precision;
      v_lng     := nullif(r ->> 'venue_lng', '')::double precision;
      v_genres := null;
      if v_source = 'ticketmaster' and jsonb_typeof(r -> 'genres') = 'array' then
        select array_agg(distinct label order by label) into v_genres
        from (
          select lower(btrim(value #>> '{}')) as label
          from jsonb_array_elements(r -> 'genres')
          where jsonb_typeof(value) = 'string'
        ) labels
        where char_length(label) between 1 and 64 and label !~ '[[:cntrl:]]'
          and label not in ('undefined', 'other');
      end if;
      v_category := nullif(btrim(r ->> 'category'), '');
      v_currency := nullif(btrim(r ->> 'price_currency'), '');
      v_image   := nullif(r ->> 'image_url', '');
      v_thumb   := nullif(r ->> 'thumb_url', '');
      -- Explore fields never skip a row: a value that doesn't parse or fit is dropped on its own.
      v_price := case when r ->> 'price_min_cents' ~ '^[0-9]{1,9}$' then (r ->> 'price_min_cents')::int end;
      begin
        v_ends := nullif(r ->> 'ends_at', '')::timestamptz;
      exception when others then
        v_ends := null;
      end;

      if v_country is not null and v_country !~ '^[A-Z]{2}$' then v_country := null; end if;
      if v_url is not null and (v_url !~ '^https://' or char_length(v_url) > 500) then v_url := null; end if;
      if v_lat is null or v_lng is null or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
        v_lat := null; v_lng := null;
      end if;
      if v_category is not null and v_category not in ('concert', 'festival', 'club', 'theatre', 'sports') then
        v_category := null;
      end if;
      -- Price and currency live and die together (events_price_pair_check).
      if v_price is null or v_price > 100000000 or v_currency is null or v_currency !~ '^[A-Z]{3}$' then
        v_price := null; v_currency := null;
      end if;
      if v_image is not null and (v_image !~ '^https://' or char_length(v_image) > 1000) then v_image := null; end if;
      if v_thumb is not null and (v_thumb !~ '^https://' or char_length(v_thumb) > 1000) then v_thumb := null; end if;
      if v_ends is not null and v_starts is not null and v_ends < v_starts then v_ends := null; end if;
      if v_artist = '' then v_artist := null; end if;
      if v_tour = '' then v_tour := null; end if;

      if v_source is null or v_sid is null or v_name is null or v_venue is null or v_starts is null then
        v_skipped := v_skipped + 1;
        continue;
      end if;

      -- 1. Same row from the same source: refresh.
      update public.events e
         set name = v_name, venue_name = v_venue,
             venue_city = coalesce(v_city, e.venue_city),
             venue_region = coalesce(v_region, e.venue_region),
             venue_country = coalesce(v_country, e.venue_country),
             starts_at = v_starts,
             local_date = coalesce(v_local, e.local_date),
             artist_name = coalesce(v_artist, e.artist_name),
             tour_name = coalesce(v_tour, e.tour_name),
             source_url = coalesce(v_url, e.source_url),
             venue_lat = coalesce(v_lat, e.venue_lat),
             venue_lng = coalesce(v_lng, e.venue_lng),
             genres = coalesce(v_genres, e.genres),
             category = coalesce(v_category, e.category),
             image_url = coalesce(v_image, e.image_url),
             thumb_url = coalesce(v_thumb, e.thumb_url),
             price_min_cents = case when v_price is not null then v_price else e.price_min_cents end,
             price_currency = case when v_price is not null then v_currency else e.price_currency end,
             -- a moved start can leave an old end before it; drop that end rather than fail the check
             ends_at = case when coalesce(v_ends, e.ends_at) >= v_starts then coalesce(v_ends, e.ends_at) end
       where e.source = v_source and e.source_id = v_sid
       returning e.id into v_id;
      if found then
        v_updated := v_updated + 1;
        continue;
      end if;

      -- 2. The same show already stored: from another source, or a second setlist.fm setlist
      -- for the same artist, day and venue.
      select e.id into v_id
        from public.events e
       where lower(coalesce(e.artist_name, e.name)) = lower(coalesce(v_artist, v_name))
         and (e.source <> v_source
              or (v_source = 'setlistfm' and e.source = 'setlistfm' and lower(e.venue_name) = lower(v_venue)))
         and (
           (e.local_date is not null and v_local is not null and e.local_date = v_local)
           or ((e.local_date is null or v_local is null)
               and e.starts_at between v_starts - interval '18 hours' and v_starts + interval '18 hours')
         )
         and (
           (e.venue_city is not null and v_city is not null and lower(e.venue_city) = lower(v_city))
           or lower(e.venue_name) = lower(v_venue)
           or (e.venue_lat is not null and v_lat is not null
               and abs(e.venue_lat - v_lat) < 0.05 and abs(e.venue_lng - v_lng) < 0.08)
         )
       limit 1;
      if v_id is not null then
        update public.events e
           set venue_city = coalesce(e.venue_city, v_city),
               venue_region = coalesce(e.venue_region, v_region),
               venue_country = coalesce(e.venue_country, v_country),
               local_date = coalesce(e.local_date, v_local),
               artist_name = coalesce(e.artist_name, v_artist),
               tour_name = coalesce(e.tour_name, v_tour),
               source_url = coalesce(e.source_url, v_url),
               -- setlist.fm only knows the city centre; a venue's own coordinates win.
               venue_lat = case when e.venue_lat is null or (e.source = 'setlistfm' and v_source <> 'setlistfm' and v_lat is not null)
                                then coalesce(v_lat, e.venue_lat) else e.venue_lat end,
               venue_lng = case when e.venue_lng is null or (e.source = 'setlistfm' and v_source <> 'setlistfm' and v_lng is not null)
                                then coalesce(v_lng, e.venue_lng) else e.venue_lng end,
               -- first non-null wins; price and currency fill together
               genres = coalesce(v_genres, e.genres),
               category = coalesce(e.category, v_category),
               image_url = coalesce(e.image_url, v_image),
               thumb_url = coalesce(e.thumb_url, v_thumb),
               price_min_cents = case when e.price_min_cents is null then v_price else e.price_min_cents end,
               price_currency = case when e.price_min_cents is null then v_currency else e.price_currency end,
               ends_at = coalesce(e.ends_at, case when v_ends >= e.starts_at then v_ends end)
         where e.id = v_id;
        v_merged := v_merged + 1;
        continue;
      end if;

      -- 3. New show.
      insert into public.events
        (name, venue_name, venue_city, venue_region, venue_country, starts_at, local_date,
         source, source_id, source_url, artist_name, tour_name, venue_lat, venue_lng,
         genres, category, ends_at, price_min_cents, price_currency, image_url, thumb_url)
      values
        (v_name, v_venue, v_city, v_region, v_country, v_starts, v_local,
         v_source, v_sid, v_url, v_artist, v_tour, v_lat, v_lng,
         coalesce(v_genres, '{}'), v_category, v_ends, v_price, v_currency, v_image, v_thumb)
      on conflict (source, source_id) do nothing;
      if found then v_inserted := v_inserted + 1; else v_skipped := v_skipped + 1; end if;
    exception when others then
      v_skipped := v_skipped + 1;
    end;
  end loop;

  return jsonb_build_object('inserted', v_inserted, 'updated', v_updated,
                            'merged', v_merged, 'skipped', v_skipped);
end;
$$;

revoke all on function public.ingest_events(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_events(jsonb) to service_role;
