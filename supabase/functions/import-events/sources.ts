// Ticketmaster Discovery (upcoming shows) and MusicBrainz (past shows) → public.events rows.
// Pure: URL builders and mappers only. The handler does the fetching.

export type EventRow = {
  name: string;
  venue_name: string;
  venue_city: string | null;
  starts_at: string; // ISO 8601, UTC
  source: "ticketmaster" | "musicbrainz";
  source_id: string;
  source_url: string | null;
};

const MAX_NAME = 200;

function clean(value: unknown, max = MAX_NAME): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.replace(/\s+/g, " ").trim();
  return trimmed ? trimmed.slice(0, max) : null;
}

/** Date-only shows are pinned to 12:00 UTC so the calendar day is the same almost everywhere. */
function dateOnly(date: string): string | null {
  return /^\d{4}-\d{2}-\d{2}$/.test(date) ? `${date}T12:00:00Z` : null;
}

function httpsURL(value: unknown): string | null {
  return typeof value === "string" && value.startsWith("https://") ? value.slice(0, 500) : null;
}

// ---------- Ticketmaster ----------------------------------------------------------------

export const TICKETMASTER_BASE = "https://app.ticketmaster.com/discovery/v2/events.json";

export type TicketmasterQuery =
  | { keyword: string }
  | { city: string; countryCode?: string };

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
  } else {
    params.set("city", query.city);
    if (query.countryCode) params.set("countryCode", query.countryCode);
  }
  return `${TICKETMASTER_BASE}?${params}`;
}

type TMEvent = {
  id?: unknown;
  name?: unknown;
  url?: unknown;
  dates?: { start?: { dateTime?: unknown; localDate?: unknown }; status?: { code?: unknown } };
  _embedded?: {
    venues?: { name?: unknown; city?: { name?: unknown } }[];
    attractions?: { name?: unknown }[];
  };
};

/** Drops typo dates: only 1950 through next year are plausible concerts. */
function plausibleYear(startsAt: string, now: Date): boolean {
  const year = Number(startsAt.slice(0, 4));
  return year >= 1950 && year <= now.getUTCFullYear() + 1;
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
    // multi-act bills keep the event's own name.
    const attractions = event._embedded?.attractions ?? [];
    const name = attractions.length === 1 ? clean(attractions[0]?.name) ?? clean(event.name) : clean(event.name);
    if (!venueName || !startsAt || !name || !plausibleYear(startsAt, now)) continue;
    rows.push({
      name,
      venue_name: venueName,
      venue_city: clean(venue?.city?.name, 120),
      starts_at: startsAt,
      source: "ticketmaster",
      source_id: id,
      source_url: httpsURL(event.url),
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
    const name = headliners.length === 1
      ? clean(headliners[0].artist?.name) ?? clean(event.name)
      : clean(event.name);
    if (!venueName || !startsAt || !name || !plausibleYear(startsAt, now)) continue;
    rows.push({
      name,
      venue_name: venueName,
      venue_city: null, // not in search results; would cost one lookup per event (1 call/sec)
      starts_at: startsAt,
      source: "musicbrainz",
      source_id: id,
      source_url: `https://musicbrainz.org/event/${id}`,
    });
  }
  return rows;
}

/** One row per (source, source_id); the last one wins. */
export function dedupe(rows: EventRow[]): EventRow[] {
  const byKey = new Map<string, EventRow>();
  for (const row of rows) byKey.set(`${row.source}:${row.source_id}`, row);
  return [...byKey.values()];
}
