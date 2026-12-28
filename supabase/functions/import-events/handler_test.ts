import { assert, assertEquals } from "jsr:@std/assert@1";
import { makeHandler, parseRequest, runKey, serviceKey } from "./handler.ts";

const BASE = "https://proj.supabase.co";
const NOW = Date.parse("2026-11-21T12:00:00Z");

const tmPage = {
  _embedded: {
    events: [{
      id: "tm1",
      name: "Arkells Tour",
      url: "https://www.ticketmaster.ca/e/1",
      dates: { start: { dateTime: "2026-11-26T00:00:00Z" } },
      _embedded: { venues: [{ name: "The 27 Club", city: { name: "Ottawa" } }], attractions: [{ name: "Arkells" }] },
    }],
  },
};
const mbPage = {
  events: [{
    id: "mb1",
    name: "Arkells at the Dome",
    "life-span": { begin: "2024-11-02" },
    relations: [{ type: "main performer", artist: { name: "Arkells" } }, { type: "held at", place: { name: "Dome" } }],
  }],
};

const sgPage = {
  meta: { total: 1 },
  events: [{
    id: 501,
    type: "concert",
    title: "Arkells",
    url: "https://seatgeek.com/e/501",
    datetime_utc: "2026-11-26T01:00:00",
    datetime_local: "2026-11-25T19:00:00",
    performers: [{ name: "Arkells", primary: true }],
    venue: { name: "The 27 Club", city: "Ottawa", state: "ON", country: "Canada", location: { lat: 45.4, lon: -75.7 } },
  }],
};
const slPage = {
  total: 1,
  page: 1,
  itemsPerPage: 20,
  setlist: [{
    id: "sl1",
    eventDate: "02-11-2024",
    url: "https://www.setlist.fm/setlist/arkells/2024/x.html",
    artist: { name: "Arkells" },
    tour: { name: "Big Feelings Tour" },
    venue: { name: "Saddledome", city: { name: "Calgary", stateCode: "AB", coords: { lat: 51.04, long: -114.07 }, country: { code: "CA" } } },
  }],
};

function setup(options: {
  env?: Record<string, string | undefined>;
  lastRun?: string;
  tmStatus?: number;
  upsertStatus?: number;
  /** MusicBrainz statuses, one per call; 200 after the list runs out. */
  mbStatuses?: number[];
  budgetResult?: "exhausted" | "error" | "invalid" | "offline";
  /** take_api_budget says no. */
  quotaUsedUp?: boolean;
  /** setlist.fm finds nothing (404). */
  setlistEmpty?: boolean;
} = {}) {
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: BASE,
    SUPABASE_SERVICE_ROLE_KEY: "eyJservice",
    SUPABASE_ANON_KEY: "eyJanon",
    TICKETMASTER_API_KEY: "TMKEY",
    MB_USER_AGENT: "Wristband/0.1.0 ( test@example.com )",
    ...options.env,
  };
  const calls: Array<{ url: string; init?: RequestInit }> = [];
  const logs: Record<string, unknown>[] = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({ url, init });
    const respond = (status: number, body?: unknown) =>
      Promise.resolve(new Response(body === undefined ? null : JSON.stringify(body), { status }));
    if (url === `${BASE}/auth/v1/user`) {
      const token = (init?.headers as Record<string, string>).Authorization;
      return token === "Bearer user-jwt" ? respond(200, { id: "u1" }) : respond(403, { error: "no user" });
    }
    if (url === `${BASE}/rest/v1/rpc/take_search_budget`) {
      if (options.budgetResult === "offline") return Promise.reject(new Error("offline"));
      if (options.budgetResult === "error") return respond(500, true);
      if (options.budgetResult === "invalid") return respond(200, "true");
      return respond(200, options.budgetResult !== "exhausted");
    }
    if (url.startsWith(`${BASE}/rest/v1/event_import_runs?select`)) {
      return respond(200, options.lastRun ? [{ ran_at: options.lastRun }] : []);
    }
    if (url.startsWith("https://app.ticketmaster.com/")) {
      return options.tmStatus ? respond(options.tmStatus, { fault: "x" }) : respond(200, tmPage);
    }
    if (url.startsWith("https://musicbrainz.org/")) {
      const status = options.mbStatuses?.shift() ?? 200;
      return status === 200 ? respond(200, mbPage) : respond(status);
    }
    if (url === `${BASE}/rest/v1/rpc/take_api_budget`) return respond(200, !options.quotaUsedUp);
    if (url === `${BASE}/rest/v1/rpc/ingest_events`) {
      return respond(options.upsertStatus ?? 200, { inserted: 1, updated: 0, merged: 0, skipped: 0 });
    }
    if (url.startsWith("https://api.seatgeek.com/")) return respond(200, sgPage);
    if (url.startsWith("https://api.setlist.fm/")) return options.setlistEmpty ? respond(404, { code: 404 }) : respond(200, slPage);
    if (url.startsWith(`${BASE}/rest/v1/event_import_runs?on_conflict`)) return respond(201);
    return respond(404);
  }) as typeof fetch;
  const sleeps: number[] = [];
  const handler = makeHandler({
    env: (name) => values[name],
    fetch: fetchFn,
    now: () => NOW,
    log: (entry) => logs.push(entry),
    sleep: (ms) => {
      sleeps.push(ms);
      return Promise.resolve();
    },
  });
  return { handler, calls, logs, sleeps };
}

type Call = { url: string; init?: RequestInit };
/** Writes of a search / city run record (not the per-user cap counter). */
const isRunWrite = (c: Call) =>
  c.url.includes("event_import_runs?on_conflict") && !JSON.parse(String(c.init?.body)).run_key.startsWith("user:");

function post(body: unknown, auth: boolean | string = true): Request {
  return new Request("https://fn/import-events", {
    method: "POST",
    headers: auth ? { Authorization: `Bearer ${auth === true ? "user-jwt" : auth}` } : {},
    body: JSON.stringify(body),
  });
}

Deno.test("search imports from both sources and records the run", async () => {
  const { handler, calls } = setup();
  const response = await handler(post({ q: "  Arkells  " }));
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { imported: 2, cached: false, ticketmaster: 1, musicbrainz: 1, setlistfm: 0, seatgeek: 0 });

  const upsert = calls.find((c) => c.url === `${BASE}/rest/v1/rpc/ingest_events`)!;
  const rows = JSON.parse(String(upsert.init?.body)).p_rows;
  assertEquals(rows.map((r: { source: string }) => r.source), ["ticketmaster", "musicbrainz"]);
  assertEquals(rows[0].artist_name, "Arkells");
  const headers = upsert.init?.headers as Record<string, string>;
  assertEquals(headers.apikey, "eyJservice");
  assertEquals(headers.Authorization, "Bearer eyJservice");

  const mb = calls.find((c) => c.url.startsWith("https://musicbrainz.org/"))!;
  assertEquals((mb.init?.headers as Record<string, string>)["User-Agent"], "Wristband/0.1.0 ( test@example.com )");
  const run = calls.find(isRunWrite)!;
  assertEquals(JSON.parse(String(run.init?.body)).run_key, "search:arkells");
});

Deno.test("a search that ran in the last day is not repeated", async () => {
  const { handler, calls } = setup({ lastRun: "2026-11-21T02:00:00Z" });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 0, cached: true });
  assertEquals(calls.length, 2); // user lookup, then the cached-run lookup
});

Deno.test("a stale run is repeated", async () => {
  const { handler } = setup({ lastRun: "2026-11-19T12:00:00Z" });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals((await response.json()).cached, false);
});

Deno.test("the anon key is not a user: 401", async () => {
  const { handler, calls } = setup();
  assertEquals((await handler(post({ q: "Arkells" }, "eyJanon"))).status, 401);
  assert(!calls.some((c) => c.url.startsWith("https://app.ticketmaster.com/")));
});

Deno.test("a user cannot run a city import: 403", async () => {
  const { handler, calls } = setup();
  assertEquals((await handler(post({ city: "Ottawa" }))).status, 403);
  assert(!calls.some((c) => c.url.startsWith("https://app.ticketmaster.com/")));
});

Deno.test("an uncached search reserves exactly one slot for the verified user", async () => {
  const { handler, calls } = setup();
  assertEquals((await handler(post({ q: "Arkells" }))).status, 200);
  const claims = calls.filter((c) => c.url.endsWith("/take_search_budget"));
  assertEquals(claims.length, 1);
  assertEquals(claims[0].init?.method, "POST");
  assertEquals(JSON.parse(String(claims[0].init?.body)), { p_user_id: "u1" });
});

for (const budgetResult of ["exhausted", "error", "invalid", "offline"] as const) {
  Deno.test(`search budget ${budgetResult} stops before provider calls or cache writes`, async () => {
    const { handler, calls } = setup({ budgetResult });
    const response = await handler(post({ q: "Arkells" }));
    assertEquals(response.status, budgetResult === "exhausted" ? 429 : 503);
    assertEquals(await response.json(), {
      error: budgetResult === "exhausted" ? "daily_limit" : "search_limit_unavailable",
    });
    assertEquals(calls.length, 3);
    assert(calls[2].url.endsWith("/take_search_budget"));
  });
}

Deno.test("a cached search doesn't count against the cap", async () => {
  const { handler, calls } = setup({ budgetResult: "exhausted", lastRun: "2026-11-21T02:00:00Z" });
  assertEquals((await handler(post({ q: "Arkells" }))).status, 200);
  assert(!calls.some((c) => c.url.endsWith("/take_search_budget")));
  assert(!calls.some((c) => c.url.includes("event_import_runs?on_conflict")));
});

Deno.test("city import uses Ticketmaster only", async () => {
  const { handler, calls } = setup();
  const response = await handler(post({ city: "Ottawa", countryCode: "ca" }, "eyJservice"));
  assertEquals(response.status, 200);
  assert(!calls.some((c) => c.url.startsWith("https://musicbrainz.org/")));
  const tm = new URL(calls.find((c) => c.url.startsWith("https://app.ticketmaster.com/"))!.url);
  assertEquals(tm.searchParams.get("city"), "Ottawa");
  assertEquals(tm.searchParams.get("countryCode"), "CA");
});

Deno.test("a Ticketmaster outage still imports MusicBrainz, and the search isn't cached", async () => {
  const { handler, logs, calls } = setup({ tmStatus: 429 });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 1, cached: false, ticketmaster: 0, musicbrainz: 1, setlistfm: 0, seatgeek: 0 });
  assert(logs.some((l) => l.step === "ticketmaster" && l.ok === false));
  assert(!calls.some(isRunWrite));
});

Deno.test("MusicBrainz 503s are retried with a pause", async () => {
  const { handler, sleeps, calls } = setup({ mbStatuses: [503, 503] });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 2, cached: false, ticketmaster: 1, musicbrainz: 1, setlistfm: 0, seatgeek: 0 });
  assertEquals(sleeps, [1200, 2500]);
  assertEquals(calls.filter((c) => c.url.startsWith("https://musicbrainz.org/")).length, 3);
  assert(calls.some(isRunWrite));
});

Deno.test("MusicBrainz still down after retries: Ticketmaster rows saved, search not cached", async () => {
  const { handler, calls } = setup({ mbStatuses: [503, 503, 503] });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 1, cached: false, ticketmaster: 1, musicbrainz: 0, setlistfm: 0, seatgeek: 0 });
  assert(calls.some((c) => c.url === `${BASE}/rest/v1/rpc/ingest_events`));
  assert(!calls.some(isRunWrite));
});

Deno.test("missing secrets skip that source instead of failing", async () => {
  const { handler, calls } = setup({ env: { TICKETMASTER_API_KEY: undefined, MB_USER_AGENT: undefined } });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 0, cached: false, ticketmaster: 0, musicbrainz: 0, setlistfm: 0, seatgeek: 0 });
  assert(!calls.some((c) => c.url.endsWith("/rpc/ingest_events")));
});

Deno.test("upsert failure is a 502", async () => {
  const { handler } = setup({ upsertStatus: 500 });
  assertEquals((await handler(post({ q: "Arkells" }))).status, 502);
});

Deno.test("rejects bad requests", async () => {
  const { handler } = setup();
  assertEquals((await handler(new Request("https://fn", { method: "GET" }))).status, 405);
  assertEquals((await handler(post({ q: "Arkells" }, false))).status, 401);
  assertEquals((await handler(post({ q: "a" }))).status, 400);
  assertEquals((await handler(post({ q: "x".repeat(81) }))).status, 400);
  assertEquals((await handler(post({ city: "Ottawa", countryCode: "CAN" }))).status, 400);
  assertEquals((await handler(post({}))).status, 400);
  const { handler: noKey } = setup({ env: { SUPABASE_SERVICE_ROLE_KEY: undefined } });
  assertEquals((await noKey(post({ q: "Arkells" }))).status, 500);
});

Deno.test("helpers", () => {
  assertEquals(runKey(parseRequest({ city: " Edmonton " })!), "city:*:edmonton");
  assertEquals(serviceKey((n) => n === "SUPABASE_SECRET_KEYS" ? '{"default":"sb_secret_x"}' : undefined), "sb_secret_x");
  assertEquals(serviceKey(() => undefined), null);
});

Deno.test("with setlist.fm and SeatGeek keys a search uses all four sources", async () => {
  const { handler, calls } = setup({ env: { SETLISTFM_API_KEY: "SLKEY", SEATGEEK_CLIENT_ID: "SGID" } });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 4, cached: false, ticketmaster: 1, musicbrainz: 1, setlistfm: 1, seatgeek: 1 });
  const sl = calls.find((c) => c.url.startsWith("https://api.setlist.fm/"))!;
  assertEquals((sl.init?.headers as Record<string, string>)["x-api-key"], "SLKEY");
  assertEquals(new URL(sl.url).searchParams.get("artistName"), "Arkells");
  assertEquals(new URL(calls.find((c) => c.url.startsWith("https://api.seatgeek.com/"))!.url).searchParams.get("q"), "Arkells");
  const budgets = calls.filter((c) => c.url.endsWith("/rpc/take_api_budget")).map((c) => JSON.parse(String(c.init?.body)).p_source);
  assertEquals(budgets, ["ticketmaster", "seatgeek", "setlistfm"]);
  const rows = JSON.parse(String(calls.find((c) => c.url.endsWith("/rpc/ingest_events"))!.init?.body)).p_rows;
  assertEquals(rows.map((r: { source: string }) => r.source).sort(), ["musicbrainz", "seatgeek", "setlistfm", "ticketmaster"]);
});

Deno.test("setlist.fm 404 is an empty result, not a failure", async () => {
  const { handler, calls } = setup({ env: { SETLISTFM_API_KEY: "SLKEY" }, setlistEmpty: true });
  const body = await (await handler(post({ q: "Nobody" }))).json();
  assertEquals(body.setlistfm, 0);
  assert(calls.some(isRunWrite)); // nothing failed, so the search is cached
});

Deno.test("a used-up quota skips that source and caches the search until midnight UTC", async () => {
  const { handler, calls } = setup({ quotaUsedUp: true });
  const body = await (await handler(post({ q: "Arkells" }))).json();
  assertEquals(body.ticketmaster, 0);
  assert(!calls.some((c) => c.url.startsWith("https://app.ticketmaster.com/")));
  const run = JSON.parse(String(calls.find(isRunWrite)?.init?.body));
  assertEquals(run.ran_at.slice(10), "T00:00:00.000Z");
});

Deno.test("user lookup uses the publishable key when the anon key is absent", async () => {
  const { handler, calls } = setup({ env: {
    SUPABASE_ANON_KEY: undefined, SUPABASE_PUBLISHABLE_KEYS: '{"default":"sb_publishable_test"}',
  } });
  assertEquals((await handler(post({ q: "Arkells" }))).status, 200);
  const auth = calls.find((call) => call.url === `${BASE}/auth/v1/user`);
  assertEquals(new Headers(auth?.init?.headers).get("apikey"), "sb_publishable_test");
});
