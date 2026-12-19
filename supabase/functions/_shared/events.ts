// Event sources → public.events rows. Shared by `import-events` (on-demand search) and
// `harvest-events` (scheduled city backfill). Pure: URL builders and mappers only; callers fetch.
//
//   Ticketmaster Discovery  upcoming shows, venue coordinates
//   SeatGeek                upcoming shows, venue coordinates
//   setlist.fm              past (and announced) shows, city coordinates, tour names
//   MusicBrainz             past shows, sparse
//
// Rows are written through public.ingest_events(), which merges the same show from different
// sources (same artist, local date and city / venue).

export type EventSource = "ticketmaster" | "musicbrainz" | "setlistfm" | "seatgeek";

export type EventRow = {
  name: string;
  venue_name: string;
  venue_city: string | null;
  starts_at: string; // ISO 8601, UTC
  source: EventSource;
  source_id: string;
  source_url: string | null;
  artist_name: string | null;
  tour_name: string | null;
  venue_region: string | null;
  venue_country: string | null; // ISO 3166-1 alpha-2
  venue_lat: number | null;
  venue_lng: number | null;
  local_date: string | null; // YYYY-MM-DD where the show happened
  category: EventCategory | null;
  genres?: string[];
  ends_at: string | null; // ISO 8601, UTC; only when parseable and not before starts_at
  price_min_cents: number | null; // set together with price_currency
  price_currency: string | null; // ISO 4217
  image_url: string | null; // hotlinked, https only
  thumb_url: string | null;
};

export type EventCategory = "concert" | "festival" | "club" | "theatre" | "sports";

const MAX_NAME = 200;

function clean(value: unknown, max = MAX_NAME): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.replace(/\s+/g, " ").trim();
  return trimmed ? trimmed.slice(0, max).trim() : null;
}

/** Date-only shows are pinned to 12:00 UTC so the calendar day is the same almost everywhere. */
function dateOnly(date: string): string | null {
  return /^\d{4}-\d{2}-\d{2}$/.test(date) ? `${date}T12:00:00Z` : null;
}

function isoDate(value: unknown): string | null {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}/.test(value) ? value.slice(0, 10) : null;
}

function httpsURL(value: unknown): string | null {
  return typeof value === "string" && value.startsWith("https://") ? value.slice(0, 500) : null;
}

// Keep signed URLs intact. The events image columns allow 1,000 characters.
function artworkURL(value: unknown): string | null {
  if (typeof value !== "string" || value.length > 1000 || !value.startsWith("https://") || /[\s\\]/u.test(value)) return null;
  const url = URL.parse(value);
  return url && !url.username && !url.password ? value : null;
}

function coordinate(value: unknown, limit: number): number | null {
  const n = typeof value === "number" ? value : typeof value === "string" ? Number(value) : NaN;
  return Number.isFinite(n) && Math.abs(n) <= limit && n !== 0 ? n : null;
}

function coords(lat: unknown, lng: unknown): { venue_lat: number | null; venue_lng: number | null } {
  const la = coordinate(lat, 90);
  const lo = coordinate(lng, 180);
  return la === null || lo === null ? { venue_lat: null, venue_lng: null } : { venue_lat: la, venue_lng: lo };
}

const COUNTRY_NAMES: Record<string, string> = {
  "canada": "CA", "united states": "US", "usa": "US", "us": "US", "united kingdom": "GB",
  "uk": "GB", "australia": "AU", "mexico": "MX", "ireland": "IE", "germany": "DE", "france": "FR",
};

function countryCode(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const v = value.trim();
  if (/^[A-Za-z]{2}$/.test(v)) return v.toUpperCase();
  return COUNTRY_NAMES[v.toLowerCase()] ?? null;
}

const NO_EXPLORE_FIELDS = {
  category: null,
  ends_at: null,
  price_min_cents: null,
  price_currency: null,
  image_url: null,
  thumb_url: null,
} as const;

/** An end time is only kept when it parses and doesn't precede the start. */
function endsAt(value: unknown, startsAt: string): string | null {
  if (typeof value !== "string" || Number.isNaN(Date.parse(value))) return null;
  const end = Date.parse(value);
  return end >= Date.parse(startsAt) ? new Date(end).toISOString() : null;
}

/** Major-unit price to integer cents, or null when it isn't a plausible non-negative number. */
function cents(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 1_000_000
    ? Math.round(value * 100)
    : null;
}

/** Drops typo dates: only 1950 through next year are plausible concerts. */
function plausibleYear(startsAt: string, now: Date): boolean {
  const year = Number(startsAt.slice(0, 4));
  return year >= 1950 && year <= now.getUTCFullYear() + 1;
}

/** "Artist - The Big Tour" / "Artist: Big Tour 2026" → "The Big Tour" (only when it says tour). */
export function tourFromTitle(title: string | null): string | null {
  if (!title) return null;
  const match = title.match(/^.+?\s[-–—:]\s(.+)$/);
  const tail = match?.[1]?.trim();
  return tail && /\btour\b/i.test(tail) ? tail.slice(0, 100).trim() : null;
}

// ---------- Ticketmaster ----------------------------------------------------------------

export const TICKETMASTER_BASE = "https://app.ticketmaster.com/discovery/v2/events.json";

export type TicketmasterQuery =
  | { keyword: string }
  | { city: string; countryCode?: string }
  | { geoPoint: string; radiusKm: number; startDateTime?: string; endDateTime?: string };

export function ticketmasterURL(apiKey: string, query: TicketmasterQuery, page = 0, size = 100): string {
  const params = new URLSearchParams({
    apikey: apiKey,
    classificationName: "music",
    sort: "date,asc",
    size: String(size),
    page: String(page),
  });
  if ("keyword" in query) {
    params.set("keyword", query.keyword);
  } else if ("city" in query) {
    params.set("city", query.city);
    if (query.countryCode) params.set("countryCode", query.countryCode);
  } else {
    params.set("geoPoint", query.geoPoint);
    params.set("radius", String(query.radiusKm));
    params.set("unit", "km");
    if (query.startDateTime) params.set("startDateTime", query.startDateTime);
    if (query.endDateTime) params.set("endDateTime", query.endDateTime);
  }
  return `${TICKETMASTER_BASE}?${params}`;
}

type TMImage = { url?: unknown; ratio?: unknown; width?: unknown; fallback?: unknown };
type TMClassification = {
  primary?: unknown;
  segment?: { name?: unknown };
  genre?: { name?: unknown };
  subGenre?: { name?: unknown };
  type?: { name?: unknown };
  subType?: { name?: unknown };
};
type TMPriceRange = { min?: unknown; currency?: unknown };

type TMEvent = {
  id?: unknown;
  images?: TMImage[];
  classifications?: TMClassification[];
  priceRanges?: TMPriceRange[];
  name?: unknown;
  url?: unknown;
  dates?: {
    start?: { dateTime?: unknown; localDate?: unknown };
    end?: { dateTime?: unknown };
    status?: { code?: unknown };
  };
  _embedded?: {
    venues?: {
      name?: unknown;
      city?: { name?: unknown };
      state?: { stateCode?: unknown; name?: unknown };
      country?: { countryCode?: unknown };
      location?: { latitude?: unknown; longitude?: unknown };
    }[];
    attractions?: { name?: unknown; images?: TMImage[] }[];
  };
};

export function ticketmasterTotal(body: unknown): number {
  const total = (body as { page?: { totalElements?: unknown } } | null)?.page?.totalElements;
  return typeof total === "number" ? total : 0;
}

function usableImages(images: unknown): { url: string; ratio: unknown; width: number }[] {
  if (!Array.isArray(images)) return [];
  const pool: { url: string; ratio: unknown; width: number }[] = [];
  for (const image of images as TMImage[]) {
    const url = artworkURL(image?.url);
    if (!url || image.fallback === true) continue;
    pool.push({ url, ratio: image.ratio, width: typeof image.width === "number" ? image.width : 0 });
  }
  return pool;
}

/**
 * Hotlinked images for a Ticketmaster event. The pool is the event's own non-fallback images, or
 * the first attraction's when there are none. `image_url` is the 16:9 closest to 1024 px wide
 * (else the widest); `thumb_url` is the smallest one at least 200 px wide (else `image_url`).
 */
export function pickTicketmasterImages(
  eventImages: unknown,
  attractionImages?: unknown,
): { image_url: string | null; thumb_url: string | null } {
  let pool = usableImages(eventImages);
  if (pool.length === 0) pool = usableImages(attractionImages);
  const wide = pool.filter((i) => i.ratio === "16_9");
  const image = wide.length > 0
    ? wide.reduce((best, i) => Math.abs(i.width - 1024) < Math.abs(best.width - 1024) ? i : best)
    : pool.reduce<typeof pool[number] | null>((best, i) => !best || i.width > best.width ? i : best, null);
  if (!image) return { image_url: null, thumb_url: null };
  const small = pool.filter((i) => i.width >= 200)
    .reduce<typeof pool[number] | null>((best, i) => !best || i.width < best.width ? i : best, null);
  return { image_url: image.url, thumb_url: small?.url ?? image.url };
}

/** The primary classification (else the first) decides: any "festival" name wins, then segment. */
export function ticketmasterCategory(classifications: unknown): EventCategory | null {
  if (!Array.isArray(classifications) || classifications.length === 0) return null;
  const list = classifications as TMClassification[];
  const c = list.find((x) => x?.primary === true) ?? list[0];
  const names = [c?.segment, c?.genre, c?.subGenre, c?.type, c?.subType].map((n) => n?.name);
  if (names.some((n) => typeof n === "string" && /festival/i.test(n))) return "festival";
  switch (c?.segment?.name) {
    case "Music": return "concert";
    case "Sports": return "sports";
    case "Arts & Theatre": return "theatre";
    default: return null;
  }
}

/** Lowest valid `min` across price ranges, in cents, with its currency. */
export function ticketmasterPrice(priceRanges: unknown): { price_min_cents: number | null; price_currency: string | null } {
  let best: { price_min_cents: number; price_currency: string } | null = null;
  if (Array.isArray(priceRanges)) {
    for (const range of priceRanges as TMPriceRange[]) {
      const min = cents(range?.min);
      const currency = range?.currency;
      if (min === null || typeof currency !== "string" || !/^[A-Z]{3}$/.test(currency)) continue;
      if (!best || min < best.price_min_cents) best = { price_min_cents: min, price_currency: currency };
    }
  }
  return best ?? { price_min_cents: null, price_currency: null };
}

function ticketmasterGenres(classifications: unknown): string[] {
  const labels = new Set<string>();
  if (!Array.isArray(classifications)) return [];
  for (const item of classifications as TMClassification[]) {
    if (item?.segment?.name !== "Music") continue;
    for (const value of [item.genre?.name, item.subGenre?.name]) {
      if (typeof value !== "string") continue;
      const label = value.normalize("NFC").trim().replace(/\s+/gu, " ").toLowerCase();
      if (!label || label === "undefined" || label === "other" || label.length > 64 || /\p{Cc}/u.test(label)) continue;
      labels.add(label);
    }
  }
  return [...labels];
}

export function mapTicketmaster(body: unknown, now = new Date()): EventRow[] {
  const events = (body as { _embedded?: { events?: TMEvent[] } } | null)?._embedded?.events;
  if (!Array.isArray(events)) return [];
  const rows: EventRow[] = [];
  for (const event of events) {
    const id = clean(event.id, 100);
    if (!id || event.dates?.status?.code === "cancelled") continue;
    const venue = event._embedded?.venues?.[0];
    const venueName = clean(venue?.name);
    const start = event.dates?.start;
    const startsAt = typeof start?.dateTime === "string" && !Number.isNaN(Date.parse(start.dateTime))
      ? new Date(start.dateTime).toISOString()
      : typeof start?.localDate === "string" ? dateOnly(start.localDate) : null;
    // One headliner: name the show after them (like the rest of the catalogue). Festivals and
    // multi-act bills keep the event's own name. The first attraction is the headliner.
    const attractions = event._embedded?.attractions ?? [];
    const category = ticketmasterCategory(event.classifications);
    const title = clean(event.name);
    const name = category !== "festival" && attractions.length === 1 ? clean(attractions[0]?.name) ?? title : title;
    if (!venueName || !startsAt || !name || !plausibleYear(startsAt, now)) continue;
    const genres = ticketmasterGenres(event.classifications);
    rows.push({
      ...(genres.length ? { genres } : {}),
      name,
      venue_name: venueName,
      venue_city: clean(venue?.city?.name, 120),
      starts_at: startsAt,
      source: "ticketmaster",
      source_id: id,
      source_url: httpsURL(event.url),
      artist_name: clean(attractions[0]?.name, 100),
      tour_name: tourFromTitle(title),
      venue_region: clean(venue?.state?.stateCode, 80) ?? clean(venue?.state?.name, 80),
      venue_country: countryCode(venue?.country?.countryCode),
      ...coords(venue?.location?.latitude, venue?.location?.longitude),
      local_date: isoDate(start?.localDate) ?? isoDate(startsAt),
      category,
      ends_at: endsAt(event.dates?.end?.dateTime, startsAt),
      ...ticketmasterPrice(event.priceRanges),
      ...pickTicketmasterImages(event.images, category === "festival" ? undefined : attractions[0]?.images),
    });
  }
  return rows;
}

// ---------- SeatGeek --------------------------------------------------------------------

export const SEATGEEK_BASE = "https://api.seatgeek.com/2/events";

export type SeatGeekQuery =
  | { q: string }
  | { lat: number; lon: number; rangeMi: number };

export function seatgeekURL(clientID: string, query: SeatGeekQuery, page = 1, perPage = 100): string {
  const params = new URLSearchParams({
    client_id: clientID,
    "taxonomies.name": "concert",
    sort: "datetime_utc.asc",
    per_page: String(perPage),
    page: String(page),
  });
  if ("q" in query) {
    params.set("q", query.q);
  } else {
    params.set("lat", String(query.lat));
    params.set("lon", String(query.lon));
    params.set("range", `${query.rangeMi}mi`);
  }
  return `${SEATGEEK_BASE}?${params}`;
}

type SGEvent = {
  id?: unknown;
  title?: unknown;
  type?: unknown;
  url?: unknown;
  datetime_utc?: unknown;
  datetime_local?: unknown;
  datetime_tbd?: unknown;
  enddatetime_utc?: unknown;
  taxonomies?: { name?: unknown }[];
  stats?: { lowest_price?: unknown };
  performers?: { name?: unknown; primary?: unknown; image?: unknown; images?: { huge?: unknown } }[];
  venue?: {
    name?: unknown;
    city?: unknown;
    state?: unknown;
    country?: unknown;
    location?: { lat?: unknown; lon?: unknown };
  };
};

/** A type or taxonomy name decides; SeatGeek's taxonomy `sports` covers every league. */
export function seatgeekCategory(type: unknown, taxonomies: unknown): EventCategory | null {
  const names = [type, ...(Array.isArray(taxonomies) ? (taxonomies as { name?: unknown }[]).map((t) => t?.name) : [])]
    .filter((n): n is string => typeof n === "string")
    .map((n) => n.toLowerCase());
  if (names.some((n) => /festival/.test(n))) return "festival";
  if (names.includes("concert")) return "concert";
  if (names.some((n) => n === "theater" || n === "broadway")) return "theatre";
  if (names.includes("sports")) return "sports";
  return null;
}

export function seatgeekTotal(body: unknown): number {
  const total = (body as { meta?: { total?: unknown } } | null)?.meta?.total;
  return typeof total === "number" ? total : 0;
}

export function mapSeatGeek(body: unknown, now = new Date()): EventRow[] {
  const events = (body as { events?: SGEvent[] } | null)?.events;
  if (!Array.isArray(events)) return [];
  const rows: EventRow[] = [];
  for (const event of events) {
    const id = typeof event.id === "number" || typeof event.id === "string" ? String(event.id) : null;
    if (!id || (event.type && event.type !== "concert" && !/festival/.test(String(event.type)))) continue;
    const venue = event.venue;
    const venueName = clean(venue?.name);
    const local = isoDate(event.datetime_local);
    const utc = typeof event.datetime_utc === "string" ? `${event.datetime_utc.replace(/Z$/, "")}Z` : null;
    const startsAt = event.datetime_tbd === true || !utc || Number.isNaN(Date.parse(utc))
      ? (local ? dateOnly(local) : null)
      : new Date(utc).toISOString();
    const performers = Array.isArray(event.performers) ? event.performers : [];
    const headliner = performers.find((p) => p.primary === true) ?? performers[0];
    const category = seatgeekCategory(event.type, event.taxonomies);
    // SeatGeek provides performer photos, which cannot represent an entire festival.
    const portrait = category === "festival" ? undefined : headliner;
    const standard = artworkURL(portrait?.image);
    const full = artworkURL(portrait?.images?.huge) ?? standard;
    const title = clean(event.title);
    const name = category !== "festival" && performers.length === 1 ? clean(headliner?.name) ?? title : title;
    if (!venueName || !startsAt || !name || !plausibleYear(startsAt, now)) continue;
    rows.push({
      name,
      venue_name: venueName,
      venue_city: clean(venue?.city, 120),
      starts_at: startsAt,
      source: "seatgeek",
      source_id: id,
      source_url: httpsURL(event.url),
      artist_name: clean(headliner?.name, 100),
      tour_name: tourFromTitle(title),
      venue_region: clean(venue?.state, 80),
      venue_country: countryCode(venue?.country),
      ...coords(venue?.location?.lat, venue?.location?.lon),
      local_date: local ?? isoDate(startsAt),
      category,
      ends_at: endsAt(typeof event.enddatetime_utc === "string" ? `${event.enddatetime_utc.replace(/Z$/, "")}Z` : null, startsAt),
      // SeatGeek gives no currency; only US venues are known to be USD.
      ...(countryCode(venue?.country) === "US" && cents(event.stats?.lowest_price) !== null
        ? { price_min_cents: cents(event.stats?.lowest_price), price_currency: "USD" }
        : { price_min_cents: null, price_currency: null }),
      image_url: full,
      thumb_url: standard !== full ? standard : null,
    });
  }
  return rows;
}

// ---------- setlist.fm ------------------------------------------------------------------

export const SETLISTFM_BASE = "https://api.setlist.fm/rest/1.0";

export function setlistHeaders(apiKey: string): Record<string, string> {
  return { "x-api-key": apiKey, Accept: "application/json", "Accept-Language": "en" };
}

export function setlistCitiesURL(name: string, countryCode: string): string {
  return `${SETLISTFM_BASE}/search/cities?${new URLSearchParams({ name, country: countryCode, p: "1" })}`;
}

export type SetlistQuery =
  | { cityId: string; year: number }
  | { artistName: string };

export function setlistSearchURL(query: SetlistQuery, page = 1): string {
  const params = "cityId" in query
    ? new URLSearchParams({ cityId: query.cityId, year: String(query.year), p: String(page) })
    : new URLSearchParams({ artistName: query.artistName, p: String(page) });
  return `${SETLISTFM_BASE}/search/setlists?${params}`;
}

type SLCity = {
  id?: unknown;
  name?: unknown;
  stateCode?: unknown;
  coords?: { lat?: unknown; long?: unknown };
  country?: { code?: unknown };
};

const fold = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().trim();

/** setlist.fm's id for a city: exact name (accents ignored) in the right province / state. */
export function pickSetlistCity(body: unknown, name: string, regionCode: string | null): string | null {
  const cities = (body as { cities?: SLCity[] } | null)?.cities;
  if (!Array.isArray(cities)) return null;
  const wanted = [fold(name), fold(name.replace(/\s+city$/i, ""))];
  const matches = cities.filter((c) => typeof c.name === "string" && wanted.includes(fold(c.name)));
  const best = matches.find((c) => !regionCode || c.stateCode === regionCode) ?? (regionCode ? undefined : matches[0]);
  return best && (typeof best.id === "string" || typeof best.id === "number") ? String(best.id) : null;
}

export function setlistPaging(body: unknown): { total: number; page: number; perPage: number } {
  const b = (body ?? {}) as { total?: unknown; page?: unknown; itemsPerPage?: unknown };
  return {
    total: typeof b.total === "number" ? b.total : 0,
    page: typeof b.page === "number" ? b.page : 1,
    perPage: typeof b.itemsPerPage === "number" && b.itemsPerPage > 0 ? b.itemsPerPage : 20,
  };
}

type SLSetlist = {
  id?: unknown;
  eventDate?: unknown; // dd-MM-yyyy
  url?: unknown;
  artist?: { name?: unknown };
  tour?: { name?: unknown } | null;
  venue?: { name?: unknown; city?: SLCity & { state?: unknown } };
};

export function mapSetlist(body: unknown, now = new Date()): EventRow[] {
  const setlists = (body as { setlist?: SLSetlist[] } | null)?.setlist;
  if (!Array.isArray(setlists)) return [];
  const rows: EventRow[] = [];
  for (const setlist of setlists) {
    const id = clean(setlist.id, 100);
    const date = typeof setlist.eventDate === "string"
      ? setlist.eventDate.match(/^(\d{2})-(\d{2})-(\d{4})$/)
      : null;
    const local = date ? `${date[3]}-${date[2]}-${date[1]}` : null;
    const startsAt = local ? dateOnly(local) : null;
    const artist = clean(setlist.artist?.name, 100);
    const venueName = clean(setlist.venue?.name);
    const city = setlist.venue?.city;
    if (!id || !startsAt || !artist || !venueName || !plausibleYear(startsAt, now)) continue;
    rows.push({
      name: artist,
      venue_name: venueName,
      venue_city: clean(city?.name, 120),
      starts_at: startsAt,
      source: "setlistfm",
      source_id: id,
      source_url: httpsURL(setlist.url),
      artist_name: artist,
      tour_name: clean(setlist.tour?.name, 100),
      venue_region: clean(city?.stateCode, 80) ?? clean(city?.state, 80),
      venue_country: countryCode(city?.country?.code),
      ...coords(city?.coords?.lat, city?.coords?.long),
      local_date: local,
      ...NO_EXPLORE_FIELDS,
    });
  }
  return rows;
}

// ---------- MusicBrainz -----------------------------------------------------------------

export const MUSICBRAINZ_BASE = "https://musicbrainz.org/ws/2/event";

/** Escapes Lucene syntax so user input is searched as plain words. */
export function luceneEscape(text: string): string {
  return text.replace(/([+\-!(){}\[\]^"~*?:\\\/]|&&|\|\|)/g, "\\$1");
}

export function musicbrainzURL(query: string, limit = 50): string {
  const params = new URLSearchParams({
    query: `${luceneEscape(query)} AND (type:Concert OR type:Festival)`,
    fmt: "json",
    limit: String(limit),
  });
  return `${MUSICBRAINZ_BASE}?${params}`;
}

type MBRelation = {
  type?: unknown;
  artist?: { name?: unknown };
  place?: { name?: unknown };
};

type MBEvent = {
  id?: unknown;
  name?: unknown;
  cancelled?: unknown;
  "life-span"?: { begin?: unknown };
  relations?: MBRelation[];
};

export function mapMusicBrainz(body: unknown, now = new Date()): EventRow[] {
  const events = (body as { events?: MBEvent[] } | null)?.events;
  if (!Array.isArray(events)) return [];
  const rows: EventRow[] = [];
  for (const event of events) {
    const id = clean(event.id, 100);
    if (!id || event.cancelled === true) continue;
    const begin = event["life-span"]?.begin;
    const startsAt = typeof begin === "string" ? dateOnly(begin) : null;
    const relations = Array.isArray(event.relations) ? event.relations : [];
    const venueName = clean(relations.find((r) => r.type === "held at" && r.place)?.place?.name);
    const headliners = relations.filter((r) => r.type === "main performer" && r.artist);
    const title = clean(event.name);
    const name = headliners.length === 1 ? clean(headliners[0].artist?.name) ?? title : title;
    if (!venueName || !startsAt || !name || !plausibleYear(startsAt, now)) continue;
    rows.push({
      name,
      venue_name: venueName,
      venue_city: null, // not in search results; would cost one lookup per event (1 call/sec)
      starts_at: startsAt,
      source: "musicbrainz",
      source_id: id,
      source_url: `https://musicbrainz.org/event/${id}`,
      artist_name: clean(headliners[0]?.artist?.name, 100),
      tour_name: tourFromTitle(title),
      venue_region: null,
      venue_country: null,
      venue_lat: null,
      venue_lng: null,
      local_date: isoDate(begin),
      ...NO_EXPLORE_FIELDS,
    });
  }
  return rows;
}

// ---------- shared --------------------------------------------------------------------

/** One row per (source, source_id); the last one wins. */
export function dedupe(rows: EventRow[]): EventRow[] {
  const byKey = new Map<string, EventRow>();
  for (const row of rows) byKey.set(`${row.source}:${row.source_id}`, row);
  return [...byKey.values()];
}

const GEOHASH = "0123456789bcdefghjkmnpqrstuvwxyz";

/** Standard geohash, used for Ticketmaster's geoPoint radius search. */
export function geohash(lat: number, lng: number, precision = 7): string {
  let latRange = [-90, 90];
  let lngRange = [-180, 180];
  let hash = "";
  let bit = 0;
  let ch = 0;
  let even = true;
  while (hash.length < precision) {
    const range = even ? lngRange : latRange;
    const value = even ? lng : lat;
    const mid = (range[0] + range[1]) / 2;
    if (value >= mid) {
      ch |= 1 << (4 - bit);
      range[0] = mid;
    } else {
      range[1] = mid;
    }
    if (even) lngRange = range; else latRange = range;
    even = !even;
    if (bit < 4) {
      bit++;
    } else {
      hash += GEOHASH[ch];
      bit = 0;
      ch = 0;
    }
  }
  return hash;
}
