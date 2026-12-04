-- Artist photos from Wikidata + Wikimedia Commons (edge function `artist-photos`, every 20 minutes).
-- Ticketmaster photos always win: a Wikimedia photo only fills an artist with no image, and a later
-- Ticketmaster single-act photo replaces it and clears its credit. The credit is read at query time
-- (20261205120100_explore_photo_credit.sql), so there is no events DDL and no backfill.

-- shortcut: this takes artists then events, the reverse of the harvester's triggers, so the push can hit a
-- deadlock (one side is rolled back, no data lost). Retry the push; the CLI runs no transaction, so LOCK TABLE can't fix it here.

alter table public.artists
  add column image_credit     text,
  add column image_credit_url text,
  add column photo_checked_at timestamptz;

-- No defaults, so no table rewrite; the checks are one scan of the table.
alter table public.artists
  add constraint artists_image_credit_check check (image_credit is null or (
    image_url is not null and char_length(image_credit) between 1 and 200 and image_credit !~ '[[:cntrl:]]')),
  add constraint artists_image_credit_url_check check (image_credit_url is null or (
    image_credit_url ~ '^https://commons\.wikimedia\.org/wiki/File:' and char_length(image_credit_url) <= 1000));

-- ---------- Ticketmaster first (redefines 20261203120000_artists.sql; triggers unchanged) ----------
create or replace function public.sync_event_artist()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- shortcut: two ingests inserting new artists in opposite orders in one statement could deadlock; the harvester
  -- retries next minute, so no ordering here. Upgrade if harvest logs ever show deadlocks on artists.
  insert into public.artists (name) values (new.artist_name) on conflict (name_key) do nothing;
  -- A copied Wikimedia photo never writes back to artists.
  if new.image_url is not null and lower(new.name) = lower(new.artist_name)
     and new.image_url !~ '^https://(upload|thumb)\.wikimedia\.org/' then
    update public.artists a
       set image_url = new.image_url, thumb_url = new.thumb_url,
           image_credit = null, image_credit_url = null
     where a.name_key = lower(new.artist_name)
       and (a.image_url is null
            or (new.source = 'ticketmaster' and a.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/'));
  end if;
  return null;
end;
$$;

revoke all on function public.sync_event_artist() from public, anon, authenticated;

-- ---------- SeatGeek: a Wikimedia-hosted copy follows the artist's current photo (redefines 20261204140000) ----------
create or replace function public.seatgeek_artist_image()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_image text;
  v_thumb text;
begin
  select a.image_url, a.thumb_url into v_image, v_thumb
    from public.artists a
   where a.name_key = lower(new.artist_name);
  if new.image_url is null then
    if v_image is not null then
      new.image_url := v_image;
      new.thumb_url := coalesce(new.thumb_url, v_thumb);
    end if;
  else
    -- Wikimedia copy (see the trigger's WHEN): follow the artist, even to no photo.
    new.image_url := v_image;
    new.thumb_url := v_thumb;
  end if;
  return new;
end;
$$;

revoke all on function public.seatgeek_artist_image() from public, anon, authenticated;

drop trigger events_seatgeek_artist_image on public.events;
create trigger events_seatgeek_artist_image
  before insert or update on public.events
  for each row when (new.source = 'seatgeek' and new.artist_name is not null
                     and new.category is distinct from 'festival'
                     and (new.image_url is null or new.image_url ~ '^https://(upload|thumb)\.wikimedia\.org/'))
  execute function public.seatgeek_artist_image();

-- ---------- Queue and save, service role only ----------
-- Photo-less artists that are due, artists with an upcoming show first, then never-checked, then random,
-- so a failing batch can't block the queue.
create or replace function public.artist_photo_queue(p_limit int default 50)
returns table (id uuid, name text)
language sql
volatile
security definer
set search_path = ''
as $$
  with upcoming as (
    select distinct lower(e.artist_name) as k
      from public.events e
     where e.artist_name is not null and e.starts_at > now() - interval '4 hours')
  select a.id, a.name
    from public.artists a
    left join upcoming u on u.k = a.name_key
   where a.image_url is null
     and (a.photo_checked_at is null or a.photo_checked_at < now() - interval '90 days')
   order by (u.k is not null) desc, (a.photo_checked_at is null) desc, random()
   limit least(greatest(coalesce(p_limit, 50), 1), 50);
$$;

-- Stamps every row it gets; sets photo fields only where image_url is null (never replaces any image).
create or replace function public.artist_photo_save(p_rows jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  r        jsonb;
  v_id     uuid;
  v_img    text;
  v_thumb  text;
  v_credit text;
  v_url    text;
  v_photos int := 0;
  v_checked int := 0;
begin
  if jsonb_typeof(p_rows) is distinct from 'array' then
    return jsonb_build_object('photos', 0, 'checked', 0);
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    begin
      v_id := (r ->> 'id')::uuid;
    exception when others then
      continue;
    end;
    if v_id is null then continue; end if;
    v_img    := nullif(r ->> 'image_url', '');
    v_thumb  := nullif(r ->> 'thumb_url', '');
    v_credit := nullif(left(btrim(regexp_replace(coalesce(r ->> 'image_credit', ''), '[[:cntrl:]]', ' ', 'g')), 200), '');
    v_url    := nullif(r ->> 'image_credit_url', '');
    if v_img is not null and (v_img !~ '^https://(upload|thumb)\.wikimedia\.org/' or char_length(v_img) > 1000) then
      v_img := null;
    end if;
    if v_thumb is not null and (v_thumb !~ '^https://(upload|thumb)\.wikimedia\.org/' or char_length(v_thumb) > 1000) then
      v_thumb := null;
    end if;
    if v_url is not null and (v_url !~ '^https://commons\.wikimedia\.org/wiki/File:' or char_length(v_url) > 1000) then
      v_url := null;
    end if;
    if v_img is not null then
      update public.artists a
         set image_url = v_img, thumb_url = v_thumb, image_credit = coalesce(v_credit, 'Wikimedia Commons'),
             image_credit_url = v_url, photo_checked_at = now()
       where a.id = v_id and a.image_url is null;
      if found then
        v_photos := v_photos + 1;
        v_checked := v_checked + 1;
        continue;
      end if;
    end if;
    update public.artists a set photo_checked_at = now() where a.id = v_id;
    if found then v_checked := v_checked + 1; end if;
  end loop;
  return jsonb_build_object('photos', v_photos, 'checked', v_checked);
end;
$$;

do $$
declare f text;
begin
  foreach f in array array['public.artist_photo_queue(int)', 'public.artist_photo_save(jsonb)'] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end
$$;
