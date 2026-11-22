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

function setup(options: {
  env?: Record<string, string | undefined>;
  lastRun?: string;
  tmStatus?: number;
  upsertStatus?: number;
  /** MusicBrainz statuses, one per call; 200 after the list runs out. */
  mbStatuses?: number[];
  /** Searches this user already ran today (the cap counter). */
  usedToday?: number;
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
    if (url.startsWith(`${BASE}/rest/v1/event_import_runs?select=imported`)) {
      return respond(200, options.usedToday === undefined ? [] : [{ imported: options.usedToday }]);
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
    if (url.startsWith(`${BASE}/rest/v1/events`)) return respond(options.upsertStatus ?? 201);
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
  assertEquals(await response.json(), { imported: 2, cached: false, ticketmaster: 1, musicbrainz: 1 });

  const upsert = calls.find((c) => c.url.startsWith(`${BASE}/rest/v1/events?on_conflict=source,source_id`))!;
  const rows = JSON.parse(String(upsert.init?.body));
  assertEquals(rows.map((r: { source: string }) => r.source), ["ticketmaster", "musicbrainz"]);
  const headers = upsert.init?.headers as Record<string, string>;
  assertEquals(headers.apikey, "eyJservice");
  assertEquals(headers.Authorization, "Bearer eyJservice");
  assert(headers.Prefer.includes("merge-duplicates"));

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

Deno.test("a user at the daily cap gets 429; below it the count goes up", async () => {
  const { handler: capped, calls: cappedCalls } = setup({ usedToday: 30 });
  assertEquals((await capped(post({ q: "Arkells" }))).status, 429);
  assert(!cappedCalls.some((c) => c.url.startsWith("https://app.ticketmaster.com/")));

  const { handler, calls } = setup({ usedToday: 29 });
  assertEquals((await handler(post({ q: "Arkells" }))).status, 200);
  const counter = calls.filter((c) => c.url.includes("event_import_runs?on_conflict"))
    .map((c) => JSON.parse(String(c.init?.body)))
    .find((row) => row.run_key === "user:u1:2026-11-21");
  assertEquals(counter.imported, 30);
});

Deno.test("a cached search doesn't count against the cap", async () => {
  const { handler, calls } = setup({ usedToday: 30, lastRun: "2026-11-21T02:00:00Z" });
  assertEquals((await handler(post({ q: "Arkells" }))).status, 200);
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
  assertEquals(await response.json(), { imported: 1, cached: false, ticketmaster: 0, musicbrainz: 1 });
  assert(logs.some((l) => l.step === "ticketmaster" && l.ok === false));
  assert(!calls.some(isRunWrite));
});

Deno.test("MusicBrainz 503s are retried with a pause", async () => {
  const { handler, sleeps, calls } = setup({ mbStatuses: [503, 503] });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 2, cached: false, ticketmaster: 1, musicbrainz: 1 });
  assertEquals(sleeps, [1200, 2500]);
  assertEquals(calls.filter((c) => c.url.startsWith("https://musicbrainz.org/")).length, 3);
  assert(calls.some(isRunWrite));
});

Deno.test("MusicBrainz still down after retries: Ticketmaster rows saved, search not cached", async () => {
  const { handler, calls } = setup({ mbStatuses: [503, 503, 503] });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 1, cached: false, ticketmaster: 1, musicbrainz: 0 });
  assert(calls.some((c) => c.url.startsWith(`${BASE}/rest/v1/events?on_conflict`)));
  assert(!calls.some(isRunWrite));
});

Deno.test("missing secrets skip that source instead of failing", async () => {
  const { handler, calls } = setup({ env: { TICKETMASTER_API_KEY: undefined, MB_USER_AGENT: undefined } });
  const response = await handler(post({ q: "Arkells" }));
  assertEquals(await response.json(), { imported: 0, cached: false, ticketmaster: 0, musicbrainz: 0 });
  assert(!calls.some((c) => c.url.includes("/rest/v1/events?")));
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
