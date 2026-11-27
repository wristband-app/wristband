import { assert, assertEquals } from "jsr:@std/assert@1";
import { CALLS_PER_RUN, makeHandler, monthWindow, SETLIST_FLOOR_YEAR } from "./handler.ts";

const BASE = "https://proj.supabase.co";
const NOW = Date.parse("2026-11-26T12:00:00Z");
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;

type Job = Record<string, unknown>;
const edmonton = (over: Job = {}): Job => ({
  city_id: 1, name: "Edmonton", region_code: "AB", country_code: "CA", lat: 53.5461, lng: -113.4938,
  setlistfm_city_id: "5946768", cursor: {}, backfilled: false, ...over,
});

const setlistPage = (total: number) => ({
  total, page: 1, itemsPerPage: 20,
  setlist: [{
    id: "sl1", eventDate: "27-11-2026", url: "https://www.setlist.fm/setlist/x.html",
    artist: { name: "Midnight" },
    venue: { name: "Midway Music Hall", city: { name: "Edmonton", stateCode: "AB", coords: { lat: 53.55, long: -113.47 }, country: { code: "CA" } } },
  }],
});
const tmPage = (total: number) => ({
  page: { totalElements: total },
  _embedded: { events: [{
    id: "tm1", name: "Show", dates: { start: { localDate: "2026-12-01", dateTime: "2026-12-02T03:00:00Z" } },
    _embedded: { venues: [{ name: "Rogers Place", location: { latitude: "53.54", longitude: "-113.49" } }], attractions: [{ name: "Show" }] },
  }] },
});
const sgPage = (total: number) => ({
  meta: { total },
  events: [{
    id: 9, type: "concert", title: "Band", datetime_utc: "2026-12-02T03:00:00", datetime_local: "2026-12-01T20:00:00",
    performers: [{ name: "Band", primary: true }], venue: { name: "Midway", city: "Edmonton", country: "Canada", location: { lat: 53.5, lon: -113.5 } },
  }],
});

function setup(options: {
  jobs?: Partial<Record<string, Job[]>>;
  config?: Record<string, unknown>;
  budget?: boolean;
  setlist?: { status?: number; body?: unknown };
  cities?: unknown;
  tm?: unknown;
  sg?: unknown;
  env?: Record<string, string | undefined>;
} = {}) {
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: BASE,
    SUPABASE_SERVICE_ROLE_KEY: "eyJservice",
    HARVEST_SECRET: "harvest-secret",
    SETLISTFM_API_KEY: "SLKEY",
    TICKETMASTER_API_KEY: "TMKEY",
    SEATGEEK_CLIENT_ID: "SGID",
    ...options.env,
  };
  const queues: Record<string, Job[]> = {
    setlistfm: [...(options.jobs?.setlistfm ?? [])],
    ticketmaster: [...(options.jobs?.ticketmaster ?? [])],
    seatgeek: [...(options.jobs?.seatgeek ?? [])],
  };
  const calls: Array<{ url: string; body?: Record<string, unknown> }> = [];
  const saves: Record<string, unknown>[] = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    const body = init?.body ? JSON.parse(String(init.body)) : undefined;
    calls.push({ url, body });
    const respond = (status: number, payload?: unknown) =>
      Promise.resolve(new Response(payload === undefined ? null : JSON.stringify(payload), { status }));
    const rpc = url.startsWith(`${BASE}/rest/v1/rpc/`) ? url.slice(`${BASE}/rest/v1/rpc/`.length) : null;
    if (rpc === "harvest_config") {
      return respond(200, { daily_limits: { setlistfm: 1300, ticketmaster: 4300, seatgeek: 4000 }, paused: false, room: true, ...options.config });
    }
    if (rpc === "harvest_next") return respond(200, queues[body.p_source].shift() ?? null);
    if (rpc === "take_api_budget") return respond(200, options.budget ?? true);
    if (rpc === "ingest_events") return respond(200, { inserted: body.p_rows.length, updated: 0, merged: 0, skipped: 0 });
    if (rpc === "harvest_save") {
      saves.push(body);
      return respond(204);
    }
    if (rpc === "harvest_set_setlist_city") return respond(204);
    if (url.startsWith("https://api.setlist.fm/rest/1.0/search/cities")) return respond(200, options.cities ?? { cities: [] });
    if (url.startsWith("https://api.setlist.fm/")) {
      return respond(options.setlist?.status ?? 200, options.setlist?.body ?? setlistPage(25));
    }
    if (url.startsWith("https://app.ticketmaster.com/")) return respond(200, options.tm ?? tmPage(150));
    if (url.startsWith("https://api.seatgeek.com/")) return respond(200, options.sg ?? sgPage(30));
    return respond(404);
  }) as typeof fetch;
  const logs: Record<string, unknown>[] = [];
  const handler = makeHandler({ env: (n) => values[n], fetch: fetchFn, now: () => NOW, log: (e) => logs.push(e) });
  const run = (sources?: string[], secret = "harvest-secret") =>
    handler(new Request("https://fn/harvest-events", {
      method: "POST",
      headers: { "x-harvest-secret": secret },
      body: JSON.stringify(sources ? { sources } : {}),
    }));
  return { run, calls, saves, logs };
}

const nextRun = (save: Record<string, unknown>) => Date.parse(String(save.p_next_run_at));

Deno.test("needs the harvest secret", async () => {
  const { run } = setup();
  assertEquals((await run(undefined, "nope")).status, 401);
  const { run: unset } = setup({ env: { HARVEST_SECRET: undefined } });
  assertEquals((await unset(undefined, "")).status, 401);
});

Deno.test("setlist.fm: looks up the city id once, picking the exact city", async () => {
  const { run, calls, saves } = setup({
    jobs: { setlistfm: [edmonton({ setlistfm_city_id: null })] },
    cities: { cities: [{ id: "5896522", name: "Beaumont", stateCode: "AB" }, { id: "5946768", name: "Edmonton", stateCode: "AB" }] },
  });
  await run(["setlistfm"]);
  const set = calls.find((c) => c.url.endsWith("/rpc/harvest_set_setlist_city"))!;
  assertEquals(set.body, { p_city_id: 1, p_setlist_city_id: "5946768" });
  assertEquals(nextRun(saves[0]), NOW); // straight on to the setlists next run
});

Deno.test("setlist.fm: pages through a year, then moves to the year before", async () => {
  const first = setup({ jobs: { setlistfm: [edmonton({ cursor: { year: 2015, page: 1, floor: 1955 } })] }, setlist: { body: setlistPage(45) } });
  await first.run(["setlistfm"]);
  const url = new URL(first.calls.find((c) => c.url.startsWith("https://api.setlist.fm/"))!.url);
  assertEquals([url.searchParams.get("cityId"), url.searchParams.get("year"), url.searchParams.get("p")], ["5946768", "2015", "1"]);
  assertEquals(first.saves[0].p_cursor, { year: 2015, page: 2, floor: 1955 });
  assertEquals(first.saves[0].p_imported, 1);

  const last = setup({ jobs: { setlistfm: [edmonton({ cursor: { year: 2015, page: 3, floor: 1955 } })] }, setlist: { body: setlistPage(45) } });
  await last.run(["setlistfm"]);
  assertEquals(last.saves[0].p_cursor, { year: 2014, page: 1, floor: 1955 });
});

Deno.test("setlist.fm: a 404 year is empty; past the floor the city is done for a week", async () => {
  const empty = setup({ jobs: { setlistfm: [edmonton({ cursor: { year: 1990, page: 1, floor: 1955 } })] }, setlist: { status: 404, body: { code: 404 } } });
  await empty.run(["setlistfm"]);
  assertEquals(empty.saves[0].p_cursor, { year: 1989, page: 1, floor: 1955 });
  assertEquals(empty.saves[0].p_error, null);

  const done = setup({ jobs: { setlistfm: [edmonton({ cursor: { year: SETLIST_FLOOR_YEAR, page: 1, floor: SETLIST_FLOOR_YEAR } })] }, setlist: { status: 404 } });
  await done.run(["setlistfm"]);
  assertEquals(done.saves[0].p_backfilled, true);
  assertEquals(nextRun(done.saves[0]), NOW + 7 * DAY);
  assertEquals(done.saves[0].p_cursor, { year: 2027, page: 1, floor: 2025 }); // weekly refresh: last two years
});

Deno.test("setlist.fm starts at next year (announced shows) and uses one call per run", async () => {
  const { run, calls } = setup({ jobs: { setlistfm: [edmonton(), edmonton()] } });
  await run(["setlistfm"]);
  const searches = calls.filter((c) => c.url.startsWith("https://api.setlist.fm/"));
  assertEquals(searches.length, CALLS_PER_RUN.setlistfm);
  assertEquals(new URL(searches[0].url).searchParams.get("year"), "2027");
});

Deno.test("Ticketmaster: radius search, pages, then refresh tomorrow", async () => {
  const { run, calls, saves } = setup({ jobs: { ticketmaster: [edmonton(), edmonton({ cursor: { mode: "all", month: 0, page: 0 } })] }, tm: tmPage(150) });
  await run(["ticketmaster"]);
  const url = new URL(calls.find((c) => c.url.startsWith("https://app.ticketmaster.com/"))!.url);
  assertEquals([url.searchParams.get("radius"), url.searchParams.get("unit"), url.searchParams.get("size")], ["35", "km", "200"]);
  assertEquals(url.searchParams.get("geoPoint")!.length, 7);
  assertEquals(saves[0].p_backfilled, true); // 150 results fit in one page
  assertEquals(nextRun(saves[0]), NOW + DAY);
});

Deno.test("Ticketmaster: over 1,000 results switches to monthly windows", async () => {
  const big = setup({ jobs: { ticketmaster: [edmonton()] }, tm: tmPage(4000) });
  await big.run(["ticketmaster"]);
  assertEquals(big.saves[0].p_cursor, { mode: "month", month: 0, page: 0 });
  assertEquals(nextRun(big.saves[0]), NOW);

  const month = setup({ jobs: { ticketmaster: [edmonton({ cursor: { mode: "month", month: 2, page: 4 } })] }, tm: tmPage(1200) });
  await month.run(["ticketmaster"]);
  const url = new URL(month.calls.find((c) => c.url.startsWith("https://app.ticketmaster.com/"))!.url);
  assertEquals([url.searchParams.get("startDateTime"), url.searchParams.get("endDateTime")], ["2027-01-01T00:00:00Z", "2027-02-01T00:00:00Z"]);
  assertEquals(month.saves[0].p_cursor, { mode: "month", month: 3, page: 0 }); // page 4 is the last reachable
});

Deno.test("SeatGeek: pages by total, then refresh tomorrow", async () => {
  const more = setup({ jobs: { seatgeek: [edmonton()] }, sg: sgPage(250) });
  await more.run(["seatgeek"]);
  const url = new URL(more.calls.find((c) => c.url.startsWith("https://api.seatgeek.com/"))!.url);
  assertEquals([url.searchParams.get("client_id"), url.searchParams.get("range"), url.searchParams.get("lat")], ["SGID", "22mi", "53.5461"]);
  assertEquals(more.saves[0].p_cursor, { page: 2 });

  const done = setup({ jobs: { seatgeek: [edmonton({ cursor: { page: 3 } })] }, sg: sgPage(250) });
  await done.run(["seatgeek"]);
  assertEquals(done.saves[0].p_cursor, { page: 1 });
  assertEquals(nextRun(done.saves[0]), NOW + DAY);
});

Deno.test("works through several cities in one run, up to the per-run calls", async () => {
  const toronto = edmonton({ city_id: 4, name: "Toronto", region_code: "ON", lat: 43.65, lng: -79.38 });
  const { run, saves } = setup({ jobs: { seatgeek: [edmonton(), toronto, edmonton({ city_id: 9 })] }, sg: sgPage(10) });
  const body = await (await run(["seatgeek"])).json();
  assertEquals(saves.map((s) => s.p_city_id), [1, 4, 9]);
  assertEquals(body.results.seatgeek.calls, CALLS_PER_RUN.seatgeek);
  assertEquals(body.results.seatgeek.cities, ["Edmonton", "Toronto"]);
});

Deno.test("stops at the daily limit, skips setlist.fm when the database is full, honours pause", async () => {
  const capped = setup({ jobs: { seatgeek: [edmonton()] }, budget: false });
  const capBody = await (await capped.run(["seatgeek"])).json();
  assertEquals(capBody.results.seatgeek.skipped, "daily_limit");
  assert(!capped.calls.some((c) => c.url.startsWith("https://api.seatgeek.com/")));

  const full = setup({ jobs: { setlistfm: [edmonton()] }, config: { room: false } });
  const fullBody = await (await full.run(["setlistfm"])).json();
  assertEquals(fullBody.results.setlistfm, { skipped: "database_size_limit" });

  const paused = setup({ config: { paused: true } });
  assertEquals(await (await paused.run()).json(), { paused: true });

  const noKey = setup({ env: { SEATGEEK_CLIENT_ID: undefined } });
  assertEquals((await (await noKey.run(["seatgeek"])).json()).results.seatgeek, { skipped: "no_api_key" });
});

Deno.test("an API error keeps the cursor and retries in 10–15 minutes", async () => {
  const { run, saves } = setup({ jobs: { setlistfm: [edmonton({ cursor: { year: 2010, page: 4, floor: 1955 } })] }, setlist: { status: 500 } });
  await run(["setlistfm"]);
  assertEquals(saves[0].p_cursor, { year: 2010, page: 4, floor: 1955 });
  assertEquals(nextRun(saves[0]), NOW + 15 * MINUTE);
  assertEquals(saves[0].p_error, "setlists HTTP 500");
});

Deno.test("month windows", () => {
  assertEquals(monthWindow(NOW, 0), ["2026-11-26T12:00:00Z", "2026-12-01T00:00:00Z"]);
  assertEquals(monthWindow(NOW, 2), ["2027-01-01T00:00:00Z", "2027-02-01T00:00:00Z"]);
});
