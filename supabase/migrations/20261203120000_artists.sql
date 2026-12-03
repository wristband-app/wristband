-- F-SEARCH slice 1 (#177): the artists table, how new artists get into it, and two small helpers.
--
-- Events are NOT linked to artists by a column. The live database is near its size cap and giving
-- 188k events an artist_id would rewrite every row, so an artist is matched to its shows by name:
-- lower(events.artist_name) = artists.name_key, served by the existing events_artist_name_lower_idx
-- (20261121160000_events_artist_tour.sql). Nothing in this file rewrites or locks events rows.
--
-- How artists get into the table:
--   1. this migration inserts one row per case-insensitive events.artist_name (reads events only);
--   2. the triggers events_sync_artist_insert / _update insert any new name into artists whenever an
--      event arrives with an artist_name (harvest, import, merge that fills artist_name, seed).
--      They never write to events.
-- Photos come from events that already carry an image: a single-act show (lower(name) =
-- lower(artist_name)) gives a photo-less artist its photo, first one wins. No harvester change.
--
-- Pre-push check: pg_trgm must live in schema public (RPCs call public.similarity and
-- operator(public.%) under search_path = '').
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_trgm' and extnamespace = 'public'::regnamespace) then
    raise exception 'pg_trgm must be installed in schema public for the search RPCs';
  end if;
end
$$;

create table public.artists (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  name_key   text generated always as (lower(name)) stored,
  image_url  text,
  thumb_url  text,
  created_at timestamptz not null default now(),
  constraint artists_name_shape check (
    name = btrim(name) and char_length(name) between 1 and 100 and name !~ '[[:cntrl:]]'),
  constraint artists_image_url_check check (image_url is null or (image_url ~ '^https://' and char_length(image_url) <= 1000)),
  constraint artists_thumb_url_check check (thumb_url is null or (thumb_url ~ '^https://' and char_length(thumb_url) <= 1000))
);

create unique index artists_name_key_idx on public.artists (name_key);

alter table public.artists enable row level security;

create policy "artists select authenticated" on public.artists
  for select to authenticated using (true);

-- Writes happen only through the DEFINER trigger below and this migration.
revoke all on public.artists from anon;
revoke insert, update, delete, truncate on public.artists from authenticated;

-- New artists: created BEFORE the backfill below so a row committed by the every-minute harvester while this
-- migration runs is either seen by the backfill or fires the trigger. AFTER triggers, so the events row (and its shape checks) is already accepted and the
-- row itself is never rewritten. The update trigger fires only when the artist changes or an image
-- arrives, so the every-run ingest refresh costs one comparison.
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
  if new.image_url is not null and lower(new.name) = lower(new.artist_name) then
    update public.artists a
       set image_url = new.image_url, thumb_url = new.thumb_url
     where a.name_key = lower(new.artist_name) and a.image_url is null;
  end if;
  return null;
end;
$$;

revoke all on function public.sync_event_artist() from public, anon, authenticated;

create trigger events_sync_artist_insert
  after insert on public.events
  for each row when (new.artist_name is not null)
  execute function public.sync_event_artist();

create trigger events_sync_artist_update
  after update of artist_name, image_url, thumb_url on public.events
  for each row when (new.artist_name is not null
                     and (lower(new.artist_name) is distinct from lower(old.artist_name)
                          or (new.image_url is not null and new.image_url is distinct from old.image_url)))
  execute function public.sync_event_artist();

-- Backfill: one artist per case-insensitive name, shown with its most common casing. Reads events only.
insert into public.artists (name)
select mode() within group (order by e.artist_name)
from public.events e
where e.artist_name is not null
group by lower(e.artist_name)
on conflict (name_key) do nothing;

-- Photos: single-act events only (a festival poster is not an artist photo). SeatGeek first (a real
-- performer photo), then the newest show. Writes artists only.
update public.artists a
   set image_url = p.image_url, thumb_url = p.thumb_url
  from (select distinct on (lower(e.artist_name)) lower(e.artist_name) as k, e.image_url, e.thumb_url
          from public.events e
         where e.artist_name is not null and e.image_url is not null
           and lower(e.name) = lower(e.artist_name)
         order by lower(e.artist_name), (e.source = 'seatgeek') desc, e.starts_at desc, e.id) p
 where a.name_key = p.k and a.image_url is null;

create index artists_name_key_trgm_idx on public.artists using gin (name_key public.gin_trgm_ops);

-- ---------- search_anchor: the point the 300 km rule measures from --------------------------------
-- The client's point, else the median venue location of the caller's profiles.city (which matches
-- events.venue_city for catalog cities). Median per axis so a same-named city elsewhere can't drag it.
-- Null when there is neither. Called once per RPC, not per row.
create or replace function public.search_anchor(near_lng double precision default null,
                                                near_lat double precision default null)
returns extensions.geography
language sql
stable
security invoker
set search_path = ''
as $$
  select case
    when near_lng is not null and near_lat is not null
         and near_lat between -90 and 90 and near_lng between -180 and 180
      then extensions.st_setsrid(extensions.st_makepoint(near_lng, near_lat), 4326)::extensions.geography
    else (
      select extensions.st_setsrid(extensions.st_makepoint(
               percentile_cont(0.5) within group (order by c.venue_lng),
               percentile_cont(0.5) within group (order by c.venue_lat)), 4326)::extensions.geography
      from (select e.venue_lng, e.venue_lat
              from public.profiles p
              join public.events e on lower(e.venue_city) = lower(btrim(p.city))
             where p.id = auth.uid() and e.venue_lat is not null
             limit 300) c
    )
  end;
$$;

revoke all on function public.search_anchor(double precision, double precision) from public, anon;
grant execute on function public.search_anchor(double precision, double precision) to authenticated;

-- ---------- follow_artist: follow or unfollow by writing favourite_artists ------------------------
-- Idempotent, so the client can call it optimistically. Following is matched case-insensitively, so
-- an onboarding pick saved as "daniel caesar" counts as following "Daniel Caesar", and unfollow
-- removes every casing. SECURITY INVOKER: the favourite_artists self policies still decide.
create or replace function public.follow_artist(artist uuid, follow boolean default true)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_uid  uuid := auth.uid();
  v_name text;
  v_key  text;
begin
  if v_uid is null then
    raise exception 'follow_artist: not signed in' using errcode = '42501';
  end if;
  select a.name, a.name_key into v_name, v_key from public.artists a where a.id = follow_artist.artist;
  if v_name is null then
    raise exception 'follow_artist: unknown artist' using errcode = 'P0002';
  end if;
  if follow_artist.follow then
    insert into public.favourite_artists (user_id, artist_name)
    select v_uid, v_name
    where not exists (select 1 from public.favourite_artists f
                      where f.user_id = v_uid and lower(f.artist_name) = v_key)
    on conflict (user_id, artist_name) do nothing;
  else
    delete from public.favourite_artists f where f.user_id = v_uid and lower(f.artist_name) = v_key;
  end if;
  return follow_artist.follow;
end;
$$;

revoke all on function public.follow_artist(uuid, boolean) from public, anon;
grant execute on function public.follow_artist(uuid, boolean) to authenticated;
