// harvest-events: fills public.events city by city, every minute, from three sources.
//
//   setlist.fm    every past show in each city, year by year back to 1955, then a weekly
//                 refresh of the last two years. 1 call per run (API limit 2/sec, 1,440/day).
//   Ticketmaster  upcoming music within 35 km of each city; busy cities are split into monthly
//                 windows to get past the 1,000-result cap. Daily refresh. 3 calls per run.
//   SeatGeek      upcoming concerts within 22 mi of each city. Daily refresh. 3 calls per run.
//
// Cities come from public.harvest_cities (Edmonton first, then Canada, then the US); progress is
// kept per (source, city) in public.harvest_state, so each run continues where the last stopped.
// Every API call is counted in public.api_usage against harvest_settings.daily_limits, leaving
// the rest of each quota for in-app searches (import-events). setlist.fm backfilling pauses when
// the database reaches harvest_settings.max_db_bytes.
//
// Called by pg_cron (20261126130000_harvest_schedule.sql) with `x-harvest-secret`; JWT
// verification is off for this function (config.toml). A manual run can POST
// {"sources": ["setlistfm"]} to do just one source.
// Secrets: HARVEST_SECRET, SETLISTFM_API_KEY, TICKETMASTER_API_KEY, SEATGEEK_CLIENT_ID.

import {
  type EventRow,
  dedupe,
  geohash,
  mapSeatGeek,
  mapSetlist,
  mapTicketmaster,
  pickSetlistCity,
  seatgeekTotal,
  seatgeekURL,
  setlistCitiesURL,
  setlistHeaders,
  setlistPaging,
  setlistSearchURL,
  ticketmasterTotal,
  ticketmasterURL,
} from "../_shared/events.ts";

export type HarvestDeps = {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  now: () => number;
  log: (entry: Record<string, unknown>) => void;
};

export type Source = "setlistfm" | "ticketmaster" | "seatgeek";
const SOURCES: Source[] = ["setlistfm", "ticketmaster", "seatgeek"];

export const CALLS_PER_RUN: Record<Source, number> = { setlistfm: 1, ticketmaster: 3, seatgeek: 3 };
const DEFAULT_LIMITS: Record<Source, number> = { setlistfm: 1300, ticketmaster: 4300, seatgeek: 4000 };

const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;
const CALL_TIMEOUT_MS = 10_000;
export const SETLIST_FLOOR_YEAR = 1955;
const SETLIST_MAX_PAGES = 500; // setlist.fm returns at most 10,000 results per search
const TM_RADIUS_KM = 35;
const TM_PAGE_SIZE = 200;
const TM_MAX_RESULTS = 1000; // Discovery API: size * page < 1000
export const TM_MONTHS = 18;
const SG_RANGE_MI = 22;
const SG_PER_PAGE = 100;
const SG_MAX_PAGES = 50;

type Job = {
  city_id: number;
  name: string;
  region_code: string | null;
  country_code: string;
  lat: number;
  lng: number;
  setlistfm_city_id: string | null;
  cursor: Record<string, unknown>;
  backfilled: boolean;
};

type Step = {
  calls: number;
  inserted: number;
  merged: number;
  cursor: Record<string, unknown>;
  nextRunAt: number;
  backfilled?: boolean;
  error?: string;
  /** Stop this source for the rest of the run (quota or rate limit). */
  stop?: boolean;
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

function serviceKey(env: HarvestDeps["env"]): string | null {
  const legacy = env("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") ?? "");
    const first = Array.isArray(keys) ? keys[0] : Object.values(keys ?? {})[0];
    return typeof first === "string" && first ? first : null;
  } catch {
    return null;
  }
}

function restHeaders(key: string): Record<string, string> {
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json" };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  return headers;
}

async function sameSecret(a: string, b: string): Promise<boolean> {
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  const [x, y] = await Promise.all([digest(a), digest(b)]);
  let difference = 0;
  for (let i = 0; i < x.length; i++) difference |= x[i] ^ y[i];
  return difference === 0;
}

/** Ticketmaster wants "YYYY-MM-DDTHH:mm:ssZ" (no milliseconds). */
function tmDate(ms: number): string {
  return new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
}

/** [start, end) of the calendar month `offset` months after `now` (UTC); month 0 starts now. */
export function monthWindow(now: number, offset: number): [string, string] {
  const d = new Date(now);
  const start = offset === 0 ? now : Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + offset, 1);
  const end = Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + offset + 1, 1);
  return [tmDate(start), tmDate(end)];
}

export function makeHandler(deps: HarvestDeps): (request: Request) => Promise<Response> {
  const timed = (url: string, init: RequestInit = {}) =>
    deps.fetch(url, { ...init, signal: AbortSignal.timeout(CALL_TIMEOUT_MS) });

  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    const expected = deps.env("HARVEST_SECRET");
    if (!expected || !(await sameSecret(request.headers.get("x-harvest-secret") ?? "", expected))) {
      return json(401, { error: "unauthorized" });
    }
    const baseURL = deps.env("SUPABASE_URL");
    const key = serviceKey(deps.env);
    if (!baseURL || !key) return json(500, { error: "not_configured" });

    let requested: Source[] = SOURCES;
    try {
      const body = await request.json() as { sources?: unknown };
      if (Array.isArray(body?.sources)) {
        requested = SOURCES.filter((s) => (body.sources as unknown[]).includes(s));
      }
    } catch {
      // no body: all sources
    }

    async function rpc<T>(name: string, args: Record<string, unknown> = {}): Promise<T> {
      const response = await timed(`${baseURL}/rest/v1/rpc/${name}`, {
        method: "POST",
        headers: restHeaders(key!),
        body: JSON.stringify(args),
      });
      const text = await response.text();
      if (!response.ok) throw new Error(`${name}: HTTP ${response.status} ${text.slice(0, 200)}`);
      return (text ? JSON.parse(text) : null) as T;
    }

    type Config = { daily_limits?: Record<string, number>; paused?: boolean; room?: boolean; db_bytes?: number };
    let config: Config;
    try {
      config = await rpc<Config>("harvest_config");
    } catch (error) {
      deps.log({ fn: "harvest-events", ok: false, step: "config", error: String(error) });
      return json(500, { error: "config_failed" });
    }
    if (config?.paused) return json(200, { paused: true });

    const keys: Record<Source, string | undefined> = {
      setlistfm: deps.env("SETLISTFM_API_KEY"),
      ticketmaster: deps.env("TICKETMASTER_API_KEY"),
      seatgeek: deps.env("SEATGEEK_CLIENT_ID"),
    };

    async function budget(source: Source): Promise<boolean> {
      const limit = config.daily_limits?.[source] ?? DEFAULT_LIMITS[source];
      return await rpc<boolean>("take_api_budget", { p_source: source, p_calls: 1, p_limit: limit });
    }

    async function ingest(rows: EventRow[]): Promise<{ inserted: number; merged: number }> {
      if (rows.length === 0) return { inserted: 0, merged: 0 };
      const result = await rpc<{ inserted?: number; merged?: number }>("ingest_events", { p_rows: dedupe(rows) });
      return { inserted: result?.inserted ?? 0, merged: result?.merged ?? 0 };
    }

    // ---- one API call for one (source, city) ----

    async function setlistStep(job: Job, apiKey: string): Promise<Step> {
      const now = deps.now();
      const thisYear = new Date(now).getUTCFullYear();
      const fresh = { year: thisYear + 1, page: 1, floor: SETLIST_FLOOR_YEAR };
      const cursor = { ...fresh, ...job.cursor } as { year: number; page: number; floor: number };

      if (!job.setlistfm_city_id) {
        // "Quebec City" is "Québec" on setlist.fm: try the name, then without a trailing "City".
        const names = [job.name, ...(/\sCity$/i.test(job.name) ? [job.name.replace(/\s+City$/i, "")] : [])];
        let calls = 0;
        for (const name of names) {
          const response = await timed(setlistCitiesURL(name, job.country_code), { headers: setlistHeaders(apiKey) });
          calls++;
          if (response.status === 404) {
            await response.body?.cancel();
            continue;
          }
          if (!response.ok) {
            await response.body?.cancel();
            return { calls, inserted: 0, merged: 0, cursor, nextRunAt: now + 15 * MINUTE, error: `cities HTTP ${response.status}`, stop: response.status === 429 };
          }
          const id = pickSetlistCity(await response.json(), job.name, job.region_code);
          if (id) {
            await rpc("harvest_set_setlist_city", { p_city_id: job.city_id, p_setlist_city_id: id });
            return { calls, inserted: 0, merged: 0, cursor, nextRunAt: now };
          }
        }
        return { calls, inserted: 0, merged: 0, cursor, nextRunAt: now + 30 * DAY, error: "city not found on setlist.fm" };
      }

      const response = await timed(
        setlistSearchURL({ cityId: job.setlistfm_city_id, year: cursor.year }, cursor.page),
        { headers: setlistHeaders(apiKey) },
      );
      let next = { ...cursor };
      let inserted = 0;
      let merged = 0;
      if (response.status === 404) {
        // setlist.fm answers 404 for "no results": this year is done.
        await response.body?.cancel();
        next = { ...cursor, year: cursor.year - 1, page: 1 };
      } else if (!response.ok) {
        await response.body?.cancel();
        return { calls: 1, inserted: 0, merged: 0, cursor, nextRunAt: now + 15 * MINUTE, error: `setlists HTTP ${response.status}`, stop: response.status === 429 };
      } else {
        const body = await response.json();
        ({ inserted, merged } = await ingest(mapSetlist(body, new Date(now))));
        const paging = setlistPaging(body);
        const pages = Math.min(Math.ceil(paging.total / paging.perPage), SETLIST_MAX_PAGES);
        next = cursor.page < pages ? { ...cursor, page: cursor.page + 1 } : { ...cursor, year: cursor.year - 1, page: 1 };
      }

      if (next.year < next.floor) {
        // Backfill (or weekly refresh) finished: next time, only the last two years.
        return {
          calls: 1, inserted, merged, backfilled: true, nextRunAt: now + 7 * DAY,
          cursor: { year: thisYear + 1, page: 1, floor: thisYear - 1 },
        };
      }
      return { calls: 1, inserted, merged, cursor: next, nextRunAt: now };
    }

    async function ticketmasterStep(job: Job, apiKey: string): Promise<Step> {
      const now = deps.now();
      const cursor = { mode: "all", month: 0, page: 0, ...job.cursor } as { mode: string; month: number; page: number };
      const point = geohash(job.lat, job.lng, 7);
      const query = cursor.mode === "month"
        ? (() => {
          const [startDateTime, endDateTime] = monthWindow(now, cursor.month);
          return { geoPoint: point, radiusKm: TM_RADIUS_KM, startDateTime, endDateTime };
        })()
        : { geoPoint: point, radiusKm: TM_RADIUS_KM };
      const response = await timed(ticketmasterURL(apiKey, query, cursor.page, TM_PAGE_SIZE));
      if (!response.ok) {
        await response.body?.cancel();
        return { calls: 1, inserted: 0, merged: 0, cursor, nextRunAt: now + 10 * MINUTE, error: `HTTP ${response.status}`, stop: response.status === 429 };
      }
      const body = await response.json();
      const { inserted, merged } = await ingest(mapTicketmaster(body, new Date(now)));
      const total = ticketmasterTotal(body);
      const reachable = Math.min(total, TM_MAX_RESULTS);
      const done = { calls: 1, inserted, merged, backfilled: true, nextRunAt: now + DAY, cursor: { mode: "all", month: 0, page: 0 } };

      if (cursor.mode === "all" && cursor.page === 0 && total > TM_MAX_RESULTS) {
        // Too many for one query: walk month by month instead (this first page still counts).
        return { calls: 1, inserted, merged, nextRunAt: now, cursor: { mode: "month", month: 0, page: 0 } };
      }
      if ((cursor.page + 1) * TM_PAGE_SIZE < reachable) {
        return { calls: 1, inserted, merged, nextRunAt: now, cursor: { ...cursor, page: cursor.page + 1 } };
      }
      if (cursor.mode === "month" && cursor.month + 1 < TM_MONTHS) {
        return { calls: 1, inserted, merged, nextRunAt: now, cursor: { mode: "month", month: cursor.month + 1, page: 0 } };
      }
      return done;
    }

    async function seatgeekStep(job: Job, clientID: string): Promise<Step> {
      const now = deps.now();
      const cursor = { page: 1, ...job.cursor } as { page: number };
      const response = await timed(seatgeekURL(clientID, { lat: job.lat, lon: job.lng, rangeMi: SG_RANGE_MI }, cursor.page, SG_PER_PAGE));
      if (!response.ok) {
        await response.body?.cancel();
        return { calls: 1, inserted: 0, merged: 0, cursor, nextRunAt: now + 10 * MINUTE, error: `HTTP ${response.status}`, stop: response.status === 429 };
      }
      const body = await response.json();
      const { inserted, merged } = await ingest(mapSeatGeek(body, new Date(now)));
      const total = seatgeekTotal(body);
      if (cursor.page * SG_PER_PAGE < total && cursor.page < SG_MAX_PAGES) {
        return { calls: 1, inserted, merged, nextRunAt: now, cursor: { page: cursor.page + 1 } };
      }
      return { calls: 1, inserted, merged, backfilled: true, nextRunAt: now + DAY, cursor: { page: 1 } };
    }

    async function runSource(source: Source) {
      const apiKey = keys[source];
      if (!apiKey) return { skipped: "no_api_key" };
      if (source === "setlistfm" && config.room === false) return { skipped: "database_size_limit" };
      const totals = { calls: 0, inserted: 0, merged: 0, cities: [] as string[] };
      while (totals.calls < CALLS_PER_RUN[source]) {
        const job = await rpc<Job | null>("harvest_next", { p_source: source });
        if (!job) break;
        if (!(await budget(source))) return { ...totals, skipped: "daily_limit" };
        let step: Step;
        try {
          step = source === "setlistfm"
            ? await setlistStep(job, apiKey)
            : source === "ticketmaster"
            ? await ticketmasterStep(job, apiKey)
            : await seatgeekStep(job, apiKey);
        } catch (error) {
          step = { calls: 1, inserted: 0, merged: 0, cursor: job.cursor, nextRunAt: deps.now() + 15 * MINUTE, error: String(error).slice(0, 300) };
        }
        await rpc("harvest_save", {
          p_source: source,
          p_city_id: job.city_id,
          p_cursor: step.cursor,
          p_next_run_at: new Date(step.nextRunAt).toISOString(),
          p_backfilled: step.backfilled ?? false,
          p_imported: step.inserted,
          p_calls: step.calls,
          p_error: step.error ?? null,
        });
        totals.calls += step.calls;
        totals.inserted += step.inserted;
        totals.merged += step.merged;
        if (!totals.cities.includes(job.name)) totals.cities.push(job.name);
        if (step.error) deps.log({ fn: "harvest-events", source, city: job.name, ok: false, error: step.error });
        if (step.stop) break;
      }
      return totals;
    }

    const results: Record<string, unknown> = {};
    for (const source of requested) {
      try {
        results[source] = await runSource(source);
      } catch (error) {
        results[source] = { error: String(error).slice(0, 300) };
        deps.log({ fn: "harvest-events", source, ok: false, error: String(error) });
      }
    }
    deps.log({ fn: "harvest-events", ok: true, results, db_bytes: config.db_bytes });
    return json(200, { results, room: config.room ?? true });
  };
}
