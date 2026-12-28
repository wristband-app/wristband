# Events: where they come from and how the harvest runs

| Source | What | Coordinates | Quota | Used by |
|--------|------|-------------|-------|---------|
| Ticketmaster Discovery | Upcoming music | Venue | 5,000/day | harvest (4,300) + search |
| SeatGeek | Upcoming concerts | Venue | 100/minute | harvest (4,000/day) + search |
| setlist.fm | Past (and announced) shows | City centre | 1,440/day, 2/sec | harvest (1,300) + search |
| MusicBrainz | Past shows (sparse) | — | 1/sec | search only |
| `user` | Past shows people add themselves | — | 50/person/day | `add_show()`, from "Can't find your show?" |

All writes go through `public.ingest_events()`, which merges the same show from different
sources (same artist, same local date, same city or venue). A venue's coordinates replace
setlist.fm's city-centre ones.

## The harvest

`harvest-events` runs every minute (pg_cron, `20261126130000_harvest_schedule.sql`). Each run
makes 1 setlist.fm call, 3 Ticketmaster calls and 3 SeatGeek calls, city by city in
`harvest_cities.priority` order (Edmonton 1, Canada 10–28, US 100+):

- **setlist.fm**: every year from next year back to 1955, 20 shows per call; then a weekly
  refresh of the last two years. Edmonton alone is roughly a day of quota.
- **Ticketmaster**: upcoming within 35 km; split into monthly windows when a city has over
  1,000 results. Refreshed daily.
- **SeatGeek**: upcoming within 22 miles. Refreshed daily. The API sends no images, so a show takes its
  artist's photo from `artists` (`20261204140000_seatgeek_artist_images.sql`), festivals excepted.

## Setup (done once on the hosted project)

Function secrets: `SETLISTFM_API_KEY`, `SEATGEEK_CLIENT_ID`, `SEATGEEK_CLIENT_SECRET` (unused
for now), `TICKETMASTER_API_KEY`, `HARVEST_SECRET`. Vault secrets (SQL editor):

```sql
select vault.create_secret('https://<ref>.supabase.co/functions/v1/harvest-events', 'harvest_url');
select vault.create_secret('<same as HARVEST_SECRET>', 'harvest_secret');
```

## Watching it

```sql
-- Progress per city and source
select c.priority, c.name, s.source, s.backfilled, s.imported, s.calls, s.cursor, s.next_run_at, s.last_error
from harvest_state s join harvest_cities c on c.id = s.city_id
order by c.priority, s.source;

-- Calls used today
select * from api_usage where day = (now() at time zone 'utc')::date;

-- What's in the catalogue
select source, count(*), count(*) filter (where starts_at > now()) as upcoming from events group by source;

-- Recent runs (pg_net responses)
select created, status_code, left(content::text, 300) from net._http_response order by created desc limit 10;
```

## Artist photos

Edge function `artist-photos` (pg_cron `artist-photos`, every 20 minutes, reusing the vault
`harvest_url` and `harvest_secret`) gives photo-less artists a photo from Wikidata and Wikimedia Commons.
Each run takes up to 50 photo candidates and 10 more artists due for genre lookup. It makes one
Wikidata SPARQL call and up to two Commons calls, and saves the result. Misses are stamped and retried after
90 days. A run that hits any upstream error saves nothing. Secrets: `HARVEST_SECRET` and `MB_USER_AGENT`
(Wikimedia's User-Agent policy wants a contact in it; without it the function returns 500 and calls nobody).

- **Genres.** Apply the artist genres migration before updating the edge function. Existing and new
  artists share the queue. Only one matching Wikidata item with a MusicBrainz ID qualifies. Its
  English P136 labels replace the previous set, so newly ambiguous matches lose stale tags. The
  app reads up to three labels for display and omits the row when unavailable. Check coverage with
  `select count(*) filter (where cardinality(genres) > 0), count(genres_checked_at) from public.artists;`
- **Photo matching:** items with a MusicBrainz artist ID whose English label equals the artist name. One match
  is taken. With namesakes, the item with the most Wikipedia sitelinks wins only if it has at least 5 and
  at least 5 times the runner-up's; anything closer is skipped. Photos marked with personality rights are skipped.
- **Ticketmaster wins:** a Wikimedia photo only fills an artist with no image. A later Ticketmaster
  single-act show replaces it and clears the credit. SeatGeek shows copy their artist's photo and follow it
  (to the new photo, or to none) on the daily refresh.
- **Credits:** `explore_events` / `explore_search` return the credit when an event's image is its artist's
  image. A Wikimedia image with no matching credit is never returned. The app shows the credit under the
  Explore detail photo and has Settings → About → Photo credits.

```sql
-- Progress
select count(*) filter (where image_credit is not null) wiki,
       count(*) filter (where photo_checked_at is not null and image_url is null) misses,
       count(*) filter (where photo_checked_at is null and image_url is null) todo
from public.artists;
-- Job and recent runs
select jobname, schedule from cron.job where jobname = 'artist-photos';
select created, status_code, left(content::text, 300) from net._http_response order by created desc limit 5;
-- Pause
select cron.unschedule('artist-photos');
```

Logs carry `sparqlMs`, `ambiguous` and `restricted`; if `sparqlMs` grows past 10 s, halve `BATCH` in
`supabase/functions/artist-photos/handler.ts`.

**Wrong photo (runbook):** clear it and keep it from being queued again. Upcoming SeatGeek copies clear
on the next daily refresh; past copies are hidden at once by the Explore RPCs.

```sql
update public.artists
   set image_url = null, thumb_url = null, image_credit = null, image_credit_url = null,
       photo_checked_at = 'infinity'
 where name_key = lower('<artist name>');
```

## Knobs

```sql
-- Add a city (it joins the queue on the next run)
insert into harvest_cities (name, region_code, country_code, lat, lng, priority)
values ('Grande Prairie', 'AB', 'CA', 55.1707, -118.7947, 29);

-- Pause / resume everything
update harvest_settings set paused = true;

-- The database-size guard for setlist.fm backfilling (default 420 MB, the free plan is 500 MB)
update harvest_settings set max_db_bytes = 7 * 1024^3;   -- e.g. after upgrading to Pro (8 GB)

-- Change daily caps
update harvest_settings set daily_limits = '{"setlistfm": 1300, "ticketmaster": 4300, "seatgeek": 4000}';

-- Stop the schedule entirely
select cron.unschedule('harvest-events');
```

## Explore fields

The Explore map reads extra columns on `events`. They come from responses the harvest already
fetches (no new API calls) and are all nullable.

| Column | Ticketmaster | SeatGeek | setlist.fm / MusicBrainz |
|---|---|---|---|
| `category` | classification: Music = concert, Sports, Arts & Theatre = theatre, anything "festival" = festival | type / taxonomies: `festival` types are kept and become festival, otherwise concert | null |
| `ends_at` | `dates.end.dateTime` | `enddatetime_utc` | null |
| `price_min_cents` + `price_currency` | lowest `priceRanges.min` with its currency | `stats.lowest_price`, US venues only (USD; SeatGeek gives no currency) | null |
| `image_url` / `thumb_url` | best non-fallback 16:9 image near 1024 px / smallest at least 200 px | headliner huge or standard / distinct standard image | null |

- `doors_at` is written only by the dev seed for now.
- Images are hotlinked from the source CDN. Nothing is copied to Storage.
- Merge rule in `ingest_events()`: a refresh from the same source keeps the stored value when the
  new one is null. When another source merges into an existing show, the first non-null value
  wins. Price and currency always move together.
- `location` is a PostGIS point generated from `venue_lat` / `venue_lng`. Never write it.

## Terms to respect

- **setlist.fm**: free key is for non-commercial use; ask setlist.fm before monetising.
  Every setlist.fm show links back to its page (Event detail → Source).
- **Ticketmaster**: link back to the event (done), remove content they ask you to remove within
  24 hours.
- **SeatGeek**: link back to the event (done).
- **Wikimedia (Wikidata, Commons)**: photos are credited (author and licence under the Explore detail
  photo, linking to the Commons file page, plus Settings → Photo credits). Send a User-Agent with a contact
  (`MB_USER_AGENT`), keep calls sequential and use only standard thumbnail widths (1280 and 330).

## Explore photo coverage

Both import and harvest keep complete HTTPS artwork URLs up to the database
limit of 1,000 characters. Truncating a signed URL can invalidate it. When
Ticketmaster has no usable event artwork, the mapper checks the first
attraction. SeatGeek keeps a second size from the same primary performer
when available. That gives the app another URL to try if one size fails.

For existing rows, update both edge functions and let the scheduled city
harvest revisit shows in its window. Reimport older shows through the usual
source import when available. The update fills provider URLs by source and
source ID. A missing incoming URL preserves the stored value. A provider
that no longer returns a show cannot repair that row through reimport.


Map and search resolve a missing concert photo from the exact case-insensitive artist
name when both event URLs are absent. This covers past shows and photos found after
import. No backfill job is needed. Removing the artist photo removes the fallback
on the next fetch. Festivals keep their own artwork.

This read-only comparison uses the same geocoded concerts for both columns. It counts
URLs eligible for display, excluding uncredited Wikimedia copies. It cannot establish
whether the image host still serves the bytes. Check failed downloads separately.

```sql
with sample as (
  select e.source,
         e.image_url is not null and
           (e.image_url !~ '^https://(upload|thumb)\.wikimedia\.org/'
            or (e.image_url = a.image_url and a.image_credit is not null)) as original,
         e.image_url is null and e.thumb_url is null and a.image_url is not null and
           (a.image_url !~ '^https://(upload|thumb)\.wikimedia\.org/'
            or a.image_credit is not null) as borrowed
  from public.events e
  left join public.artists a on a.name_key = lower(e.artist_name)
  where e.location is not null and coalesce(e.category, 'concert') = 'concert'
)
select source, count(*) as concerts, count(*) filter (where original) as before_count,
       count(*) filter (where original or borrowed) as after_count
from sample group by source order by source;
```

### Read-only catalogue sample, 2026-12-19

Take the first 100 events per source with non-null venue_lat, ordered by id
ascending, across all dates and categories. MusicBrainz returned no rows.
The source column identifies the stored event, which can carry artwork from
a different provider after a merge.

| Event source | Sample | Stored thumbnail decoded | No URL | Credit unverified | Additional candidates decoded |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ticketmaster | 100 | 89 | 11 | 0 | 3 |
| SeatGeek | 100 | 40 | 52 | 8 | 5 |
| setlist.fm | 100 | 0 | 100 | 0 | 10 |

On this same sample, 129 stored thumbnails decoded and 18 more events had
a potential match. The latter are a projection. The anonymous catalogue
cannot confirm the actual artists table match or Wikimedia attribution.
Use the signed-in Explore response to measure what people see.

To reproduce the projection, keep the same IDs for both passes. For bare
concerts (including null category), look up Ticketmaster concerts with the
same artist_name and a full image. Require the concert title to match the
artist name case-insensitively. Take the first match by ID. Exclude festivals.
The check fetched HTTPS thumbnails only from s1.ticketm.net and i.ticketweb.com
without redirects, capped responses at 4 MB and decoded a 64-pixel preview
with macOS sips. A successful decode cannot rule out generic provider art
or two artists sharing a name. No app-generated placeholders were counted.

The SHA-256 of the 300 sorted lowercase event IDs joined with LF and no
trailing newline was
`f6a49be4380a63d02fa5c339b21f95fed3fa7a6a85ab3366d099160127b5904c`.
Catalogue changes can shift this sample. Record a fresh baseline when it changes.

Festival imports keep the event title and omit performer portraits. Existing
stored photos survive sparse updates, so review suspected past mismatches
against the provider before separately correcting any historical rows.

## Search limits

Apply migration 20261219220000 before deploying import-events. Compare the deployed
handler with the release branch first to preserve any production-only changes.
The function requires take_search_budget and returns 503 for uncached user searches
if it cannot verify the allowance. The migration reuses existing daily counters.

Each signed-in user gets 30 uncached imports per UTC day. Cached hits and scheduled
city imports use no slots. A slot is spent when reserved, even if a provider later
fails. The 31st request returns 429 (daily_limit). Provider quotas are separate.
