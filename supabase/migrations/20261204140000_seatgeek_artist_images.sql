-- SeatGeek's API no longer returns performer images (every image field is gone from /2/events and
-- /2/performers), so SeatGeek-only shows arrive photo-less. Give them their artist's photo from
-- public.artists, which Ticketmaster single-act shows fill (20261203120000_artists.sql).
--
-- BEFORE trigger, so the photo goes into the row being written: no extra row versions. There is no
-- backfill (the live database is near its size cap): ingest_events refreshes every upcoming SeatGeek
-- row daily with an UPDATE, which fires this trigger, so existing shows fill within a day, and a show
-- whose artist gains a photo later picks it up on its next refresh.
-- Festivals are skipped: a headliner's face is not the festival.
-- shortcut: a Ticketmaster duplicate merged in later keeps this artist photo (merges are first non-null
-- wins), not its own event image. Usually the same promo shot; mark fallback photos if that ever matters.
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
  if v_image is not null then
    new.image_url := v_image;
    new.thumb_url := coalesce(new.thumb_url, v_thumb);
  end if;
  return new;
end;
$$;

revoke all on function public.seatgeek_artist_image() from public, anon, authenticated;

create trigger events_seatgeek_artist_image
  before insert or update on public.events
  for each row when (new.source = 'seatgeek' and new.image_url is null and new.artist_name is not null
                     and new.category is distinct from 'festival')
  execute function public.seatgeek_artist_image();
