// import-events: fills public.events with real shows on demand.
//
//   POST { "q": "arkells" }                         search: Ticketmaster + SeatGeek (upcoming),
//                                                   setlist.fm + MusicBrainz (past)
//   POST { "city": "Edmonton", "countryCode": "CA" } city: Ticketmaster upcoming shows (cron / admin)
//
// Called by the app when a search comes back thin, and optionally on a schedule for each city.
// The gateway verifies the caller's JWT (config.toml), and the handler then requires a real
// signed-in user (the anon key is rejected). {city} imports are service-role only, and each user
// gets DAILY_SEARCH_CAP uncached searches a day. Writes use the service key, read from the
// environment, because clients can't write events. Each search / city is fetched at most once a
// day (event_import_runs), which keeps us inside Ticketmaster's 5,000 calls/day and
// MusicBrainz's 1 call/second. Ticketmaster, setlist.fm and SeatGeek calls are also counted in
// public.api_usage (shared with harvest-events) and stop at each API's daily quota. Rows go
// through public.ingest_events(), which merges the same show from different sources.
// Secrets: TICKETMASTER_API_KEY, MB_USER_AGENT, SETLISTFM_API_KEY, SEATGEEK_CLIENT_ID.

import {
  dedupe,
  type EventRow,
  mapMusicBrainz,
  mapSeatGeek,
  mapSetlist,
  mapTicketmaster,
  musicbrainzURL,
  seatgeekURL,
  setlistHeaders,
  setlistSearchURL,
  type TicketmasterQuery,
  ticketmasterURL,
} from "./sources.ts";

export type HandlerDeps = {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  now: () => number;
  log: (entry: Record<string, unknown>) => void;
  /** Waits between retries. Injected so tests don't sleep. */
  sleep?: (ms: number) => Promise<void>;
};

const DAY_MS = 24 * 60 * 60 * 1000;
const CALL_TIMEOUT_MS = 8000;
const CITY_PAGES = 2;
const DAILY_SEARCH_CAP = 30;
/** MusicBrainz answers 503 when an IP goes over 1 call/sec — shared cloud IPs hit this. */
const RETRY_DELAYS_MS = [1200, 2500];
/** Whole daily quotas (UTC day); the scheduled harvest stops lower, leaving the rest for searches. */
const DAILY_QUOTA = { ticketmaster: 4950, setlistfm: 1430, seatgeek: 4900 } as const;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** Legacy service_role JWT, or the first new-style secret key. */
export function serviceKey(env: HandlerDeps["env"]): string | null {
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

function restHeaders(key: string, extra: Record<string, string> = {}): Record<string, string> {
  // New secret keys (sb_secret_…) go in `apikey` only; legacy JWT keys also as a Bearer token.
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json", ...extra };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  return headers;
}

/** Compares secrets by SHA-256 digest, so the check doesn't leak how much of the key matched. */
async function sameSecret(a: string, b: string): Promise<boolean> {
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  const [x, y] = await Promise.all([digest(a), digest(b)]);
  let difference = 0;
  for (let i = 0; i < x.length; i++) difference |= x[i] ^ y[i];
  return difference === 0;
}

export type ImportRequest =
  | { kind: "search"; q: string }
  | { kind: "city"; city: string; countryCode?: string };

export function parseRequest(body: unknown): ImportRequest | null {
  const raw = (body ?? {}) as { q?: unknown; city?: unknown; countryCode?: unknown };
  if (typeof raw.q === "string") {
    const q = raw.q.replace(/\s+/g, " ").trim();
    return q.length >= 2 && q.length <= 80 ? { kind: "search", q } : null;
  }
  if (typeof raw.city === "string") {
    const city = raw.city.replace(/\s+/g, " ").trim();
    if (city.length < 2 || city.length > 60) return null;
    const cc = typeof raw.countryCode === "string" ? raw.countryCode.trim().toUpperCase() : undefined;
    if (cc !== undefined && !/^[A-Z]{2}$/.test(cc)) return null;
    return { kind: "city", city, countryCode: cc };
  }
  return null;
}

export function runKey(request: ImportRequest): string {
  return request.kind === "search"
    ? `search:${request.q.toLowerCase()}`
    : `city:${request.countryCode ?? "*"}:${request.city.toLowerCase()}`;
}

export function makeHandler(deps: HandlerDeps): (request: Request) => Promise<Response> {
  const timed = (url: string, init: RequestInit = {}) =>
    deps.fetch(url, { ...init, signal: AbortSignal.timeout(CALL_TIMEOUT_MS) });

  const sleep = deps.sleep ?? ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)));

  async function getJSON(url: string, headers: Record<string, string> = {}, retries: number[] = []): Promise<unknown> {
    for (let attempt = 0; ; attempt++) {
      const response = await timed(url, { headers });
      if (response.ok) return await response.json();
      await response.body?.cancel();
      if ((response.status === 503 || response.status === 429) && attempt < retries.length) {
        await sleep(retries[attempt]);
        continue;
      }
      throw new Error(`HTTP ${response.status}`);
    }
  }

  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    if (!request.headers.get("Authorization")?.startsWith("Bearer ")) {
      return json(401, { error: "unauthorized" });
    }

    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return json(400, { error: "bad_request" });
    }
    const parsed = parseRequest(body);
    if (!parsed) return json(400, { error: "bad_request" });

    const baseURL = deps.env("SUPABASE_URL");
    const key = serviceKey(deps.env);
    if (!baseURL || !key) {
      deps.log({ fn: "import-events", ok: false, reason: "missing_supabase_env" });
      return json(500, { error: "not_configured" });
    }

    // Who is calling: the service role (cron / admin), or a signed-in user. The anon key has no
    // user, so it fails here.
    const token = request.headers.get("Authorization")!.slice("Bearer ".length);
    let userId: string | null = null;
    if (!(await sameSecret(token, key))) {
      try {
        const response = await timed(`${baseURL}/auth/v1/user`, {
          headers: { apikey: deps.env("SUPABASE_ANON_KEY") ?? "", Authorization: `Bearer ${token}` },
        });
        const user = response.ok ? await response.json() as { id?: unknown } : await response.body?.cancel();
        if (typeof (user as { id?: unknown } | null)?.id === "string") userId = (user as { id: string }).id;
      } catch (error) {
        deps.log({ fn: "import-events", step: "auth", ok: false, error: String(error) });
      }
      if (!userId) return json(401, { error: "unauthorized" });
      if (parsed.kind === "city") return json(403, { error: "forbidden" });
    }
    const tmKey = deps.env("TICKETMASTER_API_KEY");
    const mbAgent = deps.env("MB_USER_AGENT");
    const setlistKey = deps.env("SETLISTFM_API_KEY");
    const seatgeekID = deps.env("SEATGEEK_CLIENT_ID");
    const keyName = runKey(parsed);

    /** Counts one call against the source's daily quota; false when the quota is used up. */
    async function budget(source: keyof typeof DAILY_QUOTA): Promise<boolean> {
      try {
        const response = await timed(`${baseURL}/rest/v1/rpc/take_api_budget`, {
          method: "POST",
          headers: restHeaders(key!),
          body: JSON.stringify({ p_source: source, p_calls: 1, p_limit: DAILY_QUOTA[source] }),
        });
        return response.ok ? (await response.json()) === true : (await response.body?.cancel(), true);
      } catch {
        return true; // bookkeeping failure: don't block the search
      }
    }

    // Skip if this exact search / city ran in the last day.
    try {
      const recent = await getJSON(
        `${baseURL}/rest/v1/event_import_runs?select=ran_at&run_key=eq.${encodeURIComponent(keyName)}`,
        restHeaders(key),
      ) as { ran_at?: string }[];
      const ranAt = Date.parse(recent?.[0]?.ran_at ?? "");
      if (!Number.isNaN(ranAt) && deps.now() - ranAt < DAY_MS) {
        return json(200, { imported: 0, cached: true });
      }
    } catch (error) {
      deps.log({ fn: "import-events", step: "runs", ok: false, error: String(error) });
    }

    // Per-user daily cap. Cached hits returned above and don't count. A read-then-write race can
    // let a burst slip a few searches past the cap; fine for quota protection.
    if (userId) {
      const capKey = `user:${userId}:${new Date(deps.now()).toISOString().slice(0, 10)}`;
      let used = 0;
      let readFailed = false;
      try {
        const rows = await getJSON(
          `${baseURL}/rest/v1/event_import_runs?select=imported&run_key=eq.${encodeURIComponent(capKey)}`,
          restHeaders(key),
        ) as { imported?: number }[];
        used = rows?.[0]?.imported ?? 0;
      } catch (error) {
        deps.log({ fn: "import-events", step: "cap", ok: false, error: String(error) });
        readFailed = true; // allow the search, but don't overwrite the real count with a guess
      }
      if (used >= DAILY_SEARCH_CAP) return json(429, { error: "daily_limit" });
      if (!readFailed) try {
        const response = await timed(`${baseURL}/rest/v1/event_import_runs?on_conflict=run_key`, {
          method: "POST",
          headers: restHeaders(key, { Prefer: "resolution=merge-duplicates,return=minimal" }),
          body: JSON.stringify({ run_key: capKey, ran_at: new Date(deps.now()).toISOString(), imported: used + 1 }),
        });
        await response.body?.cancel();
      } catch (error) {
        deps.log({ fn: "import-events", step: "cap", ok: false, error: String(error) });
      }
    }

    const counts = { ticketmaster: 0, musicbrainz: 0, setlistfm: 0, seatgeek: 0 };
    let rows: EventRow[] = [];
    // A source that failed means the search should be retried soon, not cached for a day.
    let sourceFailed = false;

    if (tmKey && !(await budget("ticketmaster"))) {
      deps.log({ fn: "import-events", step: "ticketmaster", skipped: "daily_quota" });
      sourceFailed = true;
    } else if (tmKey) {
      const query: TicketmasterQuery = parsed.kind === "search"
        ? { keyword: parsed.q }
        : { city: parsed.city, countryCode: parsed.countryCode };
      const pages = parsed.kind === "city" ? CITY_PAGES : 1;
      for (let page = 0; page < pages; page++) {
        try {
          const found = mapTicketmaster(await getJSON(ticketmasterURL(tmKey, query, page)));
          rows = rows.concat(found);
          counts.ticketmaster += found.length;
          if (found.length === 0) break;
        } catch (error) {
          deps.log({ fn: "import-events", step: "ticketmaster", ok: false, error: String(error) });
          sourceFailed = true;
          break;
        }
      }
    } else {
      deps.log({ fn: "import-events", step: "ticketmaster", skipped: "no_api_key" });
    }

    if (parsed.kind === "search" && seatgeekID && await budget("seatgeek")) {
      try {
        const found = mapSeatGeek(await getJSON(seatgeekURL(seatgeekID, { q: parsed.q }, 1, 100)));
        rows = rows.concat(found);
        counts.seatgeek = found.length;
      } catch (error) {
        deps.log({ fn: "import-events", step: "seatgeek", ok: false, error: String(error) });
        sourceFailed = true;
      }
    }

    if (parsed.kind === "search" && setlistKey && await budget("setlistfm")) {
      try {
        const response = await timed(setlistSearchURL({ artistName: parsed.q }, 1), { headers: setlistHeaders(setlistKey) });
        let found: EventRow[] = [];
        if (response.ok) {
          found = mapSetlist(await response.json());
        } else {
          await response.body?.cancel();
          // setlist.fm answers 404 when nothing matches; anything else is a failure.
          if (response.status !== 404) throw new Error(`HTTP ${response.status}`);
        }
        rows = rows.concat(found);
        counts.setlistfm = found.length;
      } catch (error) {
        deps.log({ fn: "import-events", step: "setlistfm", ok: false, error: String(error) });
        sourceFailed = true;
      }
    }

    if (parsed.kind === "search" && mbAgent) {
      try {
        const found = mapMusicBrainz(await getJSON(musicbrainzURL(parsed.q), {
          "User-Agent": mbAgent,
          Accept: "application/json",
        }, RETRY_DELAYS_MS));
        rows = rows.concat(found);
        counts.musicbrainz = found.length;
      } catch (error) {
        deps.log({ fn: "import-events", step: "musicbrainz", ok: false, error: String(error) });
        sourceFailed = true;
      }
    }

    rows = dedupe(rows);
    if (rows.length > 0) {
      try {
        // ingest_events merges the same show reported by different sources.
        const response = await timed(`${baseURL}/rest/v1/rpc/ingest_events`, {
          method: "POST",
          headers: restHeaders(key),
          body: JSON.stringify({ p_rows: rows }),
        });
        await response.body?.cancel();
        if (!response.ok) {
          deps.log({ fn: "import-events", step: "upsert", ok: false, status: response.status });
          return json(502, { error: "upsert_failed" });
        }
      } catch (error) {
        deps.log({ fn: "import-events", step: "upsert", ok: false, error: String(error) });
        return json(502, { error: "upsert_failed" });
      }
    }

    // Record the run even when nothing was found, so a dead search isn't retried all day —
    // but not when a source failed, so the next search tries it again.
    if (!sourceFailed) try {
      const response = await timed(`${baseURL}/rest/v1/event_import_runs?on_conflict=run_key`, {
        method: "POST",
        headers: restHeaders(key, { Prefer: "resolution=merge-duplicates,return=minimal" }),
        body: JSON.stringify({ run_key: keyName, ran_at: new Date(deps.now()).toISOString(), imported: rows.length }),
      });
      await response.body?.cancel();
    } catch (error) {
      deps.log({ fn: "import-events", step: "runs", ok: false, error: String(error) });
    }

    deps.log({ fn: "import-events", ok: true, run: keyName, imported: rows.length, ...counts });
    return json(200, { imported: rows.length, cached: false, ...counts });
  };
}
