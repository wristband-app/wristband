# Events: where they come from and how the harvest runs

| Source | What | Coordinates | Quota | Used by |
|--------|------|-------------|-------|---------|
| Ticketmaster Discovery | Upcoming music | Venue | 5,000/day | harvest (4,300) + search |
| SeatGeek | Upcoming concerts | Venue | 100/minute | harvest (4,000/day) + search |
| setlist.fm | Past (and announced) shows | City centre | 1,440/day, 2/sec | harvest (1,300) + search |
| MusicBrainz | Past shows (sparse) | — | 1/sec | search only |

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
| `image_url` / `thumb_url` | best non-fallback 16:9 image near 1024 px / smallest at least 200 px | headliner image / null | null |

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
