import { assert, assertEquals } from "jsr:@std/assert@1";
import { makeHandler } from "./handler.ts";

const BASE = "https://proj.supabase.co";
const UA = "Wristband/1.0 (test@example.invalid)";
const UPLOAD = "https://upload.wikimedia.org/wikipedia/commons/a/ab/";
const THUMB = "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/";
const filePath = (name: string) => `http://commons.wikimedia.org/wiki/Special:FilePath/${encodeURIComponent(name)}`;

type Binding = { name: string; item: string; links: number; image?: string; genre?: string };
const binding = (b: Binding) => ({
  ...(b.genre ? { genre: { value: b.genre } } : {}),
  name: { value: b.name }, item: { value: `http://www.wikidata.org/entity/${b.item}` },
  links: { value: String(b.links) }, ...(b.image ? { image: { value: filePath(b.image) } } : {}),
});

type Info = { thumburl?: string; descriptionurl?: string; extmetadata?: Record<string, { value: string }> };
type CommonsOptions = {
  large?: Record<string, Info | "missing">;
  small?: Record<string, Info | "missing">;
  normalized?: Array<{ from: string; to: string }>;
  errorOn?: "large" | "small";
  errorBody?: unknown;
  status?: number;
};

function pages(entries: Record<string, Info | "missing"> | undefined) {
  return Object.entries(entries ?? {}).map(([title, info]) =>
    info === "missing" ? { title, missing: true } : { title, imageinfo: [info] }
  );
}

function setup(options: {
  queue?: Array<{ id: string; name: string; genres_only?: boolean }>;
  bindings?: ReturnType<typeof binding>[];
  sparqlStatus?: number;
  sparqlHeaders?: Record<string, string>;
  sparqlThrows?: boolean;
  queueStatus?: number;
  commons?: CommonsOptions;
  env?: Record<string, string | undefined>;
} = {}) {
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: BASE, SUPABASE_SERVICE_ROLE_KEY: "eyJservice", HARVEST_SECRET: "harvest-secret", MB_USER_AGENT: UA,
    ...options.env,
  };
  const calls: Array<{ url: string; method: string; headers: Headers; body?: string }> = [];
  const saves: Array<Array<Record<string, unknown>>> = [];
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({ url, method: init?.method ?? "GET", headers: new Headers(init?.headers), body: init?.body ? String(init.body) : undefined });
    const respond = (status: number, payload?: unknown, headers?: Record<string, string>) =>
      Promise.resolve(new Response(payload === undefined ? null : JSON.stringify(payload), { status, headers }));
    if (url === `${BASE}/rest/v1/rpc/artist_metadata_queue`) {
      return options.queueStatus ? respond(options.queueStatus, { message: "boom" }) : respond(200, options.queue ?? []);
    }
    if (url === `${BASE}/rest/v1/rpc/artist_metadata_save`) {
      saves.push(JSON.parse(String(init!.body)).p_rows);
      return respond(200, { photos: 0, checked: 0 });
    }
    if (url.startsWith("https://query.wikidata.org/sparql")) {
      if (options.sparqlThrows) return Promise.reject(new DOMException("timed out", "TimeoutError"));
      return respond(options.sparqlStatus ?? 200, { results: { bindings: options.bindings ?? [] } }, options.sparqlHeaders);
    }
    if (url.startsWith("https://commons.wikimedia.org/w/api.php")) {
      const params = new URL(url).searchParams;
      const large = params.get("iiurlwidth") === "1280";
      const commons = options.commons ?? {};
      if (commons.errorOn === (large ? "large" : "small")) return respond(200, commons.errorBody ?? { error: { code: "maxlag", info: "lagged" } });
      if (commons.status) return respond(commons.status, {});
      return respond(200, { query: { normalized: commons.normalized, pages: pages(large ? commons.large : commons.small) } });
    }
    return respond(404);
  }) as typeof fetch;
  const logs: Record<string, unknown>[] = [];
  const handler = makeHandler({ env: (n) => values[n], fetch: fetchFn, now: () => 1_000, log: (e) => logs.push(e) });
  const run = (secret = "harvest-secret", method = "POST") =>
    handler(new Request("https://fn/artist-photos", { method, headers: { "x-harvest-secret": secret } }));
  const sparql = () => calls.filter((c) => c.url.startsWith("https://query.wikidata.org/"));
  const commonsCalls = () => calls.filter((c) => c.url.startsWith("https://commons.wikimedia.org/"));
  const sparqlQuery = () => new URLSearchParams(sparql()[0].body!).get("query")!;
  return { run, calls, saves, logs, sparql, commonsCalls, sparqlQuery };
}

const goodInfo = (file: string, extra: Partial<Info> = {}): Info => ({
  thumburl: `${UPLOAD}${file}`, descriptionurl: `https://commons.wikimedia.org/wiki/File:${file}`,
  extmetadata: { Artist: { value: "Raph_PH" }, LicenseShortName: { value: "CC BY 2.0" }, Restrictions: { value: "" } }, ...extra,
});
const smallInfo = (file: string): Info => ({ thumburl: `${THUMB}${file}/330px-${file}` });

/** One artist with one item and one good photo. */
const singleOptions: Parameters<typeof setup>[0] = {
  queue: [{ id: "id1", name: "Raph" }],
  bindings: [binding({ name: "Raph", item: "Q1", links: 2, image: "Raph.jpg" })],
  commons: { large: { "File:Raph.jpg": goodInfo("Raph.jpg") }, small: { "File:Raph.jpg": smallInfo("Raph.jpg") } },
};
const single = (over: Parameters<typeof setup>[0] = {}) => setup({ ...singleOptions, ...over });

Deno.test("405, 401 and not_configured make no outbound call", async () => {
  const get = setup();
  assertEquals((await get.run("harvest-secret", "GET")).status, 405);
  const wrong = setup();
  assertEquals((await wrong.run("nope")).status, 401);
  const unset = setup({ env: { MB_USER_AGENT: undefined } });
  const response = await unset.run();
  assertEquals(response.status, 500);
  assertEquals((await response.json()).error, "not_configured");
  for (const s of [get, wrong, unset]) assertEquals(s.calls.length, 0);
});

Deno.test("empty queue: 200 and no Wikimedia calls", async () => {
  const s = setup({ queue: [] });
  const response = await s.run();
  assertEquals(response.status, 200);
  assertEquals((await response.json()).checked, 0);
  assertEquals(s.sparql().length + s.commonsCalls().length, 0);
  assertEquals(s.saves.length, 0);
});

Deno.test("one run: 1 SPARQL POST, 2 Commons GETs, a save with every artist once", async () => {
  const s = setup({
    queue: [
      { id: "a", name: "Raph" }, { id: "b", name: "Aurora" }, { id: "c", name: "Nobody" }, { id: "d", name: "X" },
    ],
    bindings: [
      binding({ name: "raph", item: "Q1", links: 2, image: "Raph.jpg" }),
      binding({ name: "Aurora", item: "Q2", links: 22, image: "A.jpg" }),
      binding({ name: "Aurora", item: "Q3", links: 6, image: "B.jpg" }),
    ],
    commons: { large: { "File:Raph.jpg": goodInfo("Raph.jpg") }, small: { "File:Raph.jpg": smallInfo("Raph.jpg") } },
  });
  const response = await s.run();
  assertEquals(response.status, 200);
  assertEquals(s.sparql().length, 1);
  assertEquals(s.sparql()[0].method, "POST");
  const commons = s.commonsCalls();
  assertEquals(commons.length, 2);
  const [large, small] = commons.map((c) => new URL(c.url).searchParams);
  assertEquals(large.get("iiurlwidth"), "1280");
  assertEquals(large.get("maxlag"), "5");
  assertEquals(large.get("iiextmetadatafilter"), "Artist|LicenseShortName|Restrictions");
  assertEquals(small.get("iiurlwidth"), "330");
  assertEquals(small.get("maxlag"), "5");
  for (const c of [...s.sparql(), ...commons]) assertEquals(c.headers.get("User-Agent"), UA);
  const query = s.sparqlQuery();
  assert(query.includes("wikibase:sitelinks"));
  assert(!query.includes("altLabel"));
  assert(!query.includes('"X"'));
  assertEquals(s.saves.length, 1);
  assertEquals(s.saves[0], [
    {
      id: "a", image_url: `${UPLOAD}Raph.jpg`, thumb_url: `${THUMB}Raph.jpg/330px-Raph.jpg`,
      image_credit: "Raph_PH · CC BY 2.0", image_credit_url: "https://commons.wikimedia.org/wiki/File:Raph.jpg",
    },
    { id: "b" }, { id: "c" }, { id: "d" },
  ]);
  const log = s.logs[0];
  assertEquals([log.ok, log.checked, log.photos, log.misses, log.ambiguous], [true, 4, 1, 3, 1]);
});

Deno.test("sitelinks: a single match needs no floor", async () => {
  const s = single({ bindings: [binding({ name: "Raph", item: "Q1", links: 2, image: "Raph.jpg" })] });
  await s.run();
  assert("image_url" in s.saves[0][0]);
});

const namesakes = (top: number, second: number, topImage = true, secondImage = true) => single({
  bindings: [
    binding({ name: "Raph", item: "Q1", links: top, image: topImage ? "Raph.jpg" : undefined }),
    binding({ name: "Raph", item: "Q2", links: second, image: secondImage ? "Other.jpg" : undefined }),
  ],
});

Deno.test("sitelinks: a dominant namesake wins", async () => {
  const s = namesakes(115, 11);
  await s.run();
  assert("image_url" in s.saves[0][0]);
});

Deno.test("sitelinks: a close call is a miss and counts as ambiguous", async () => {
  const s = namesakes(22, 6);
  await s.run();
  assertEquals(s.saves[0], [{ id: "id1" }]);
  assertEquals(s.logs[0].ambiguous, 1);
  assertEquals(s.commonsCalls().length, 0);
});

Deno.test("sitelinks: the floor of 5 applies to namesakes", async () => {
  const s = namesakes(4, 0);
  await s.run();
  assertEquals(s.saves[0], [{ id: "id1" }]);
});

Deno.test("sitelinks: a winner without a photo is a miss even if the runner-up has one", async () => {
  const s = namesakes(100, 1, false, true);
  await s.run();
  assertEquals(s.saves[0], [{ id: "id1" }]);
});

Deno.test("sitelinks: equal counts are a miss", async () => {
  const s = namesakes(50, 50);
  await s.run();
  assertEquals(s.saves[0], [{ id: "id1" }]);
  assertEquals(s.logs[0].ambiguous, 1);
});

Deno.test("the @en and @mul rows of one item count once", async () => {
  const s = single({
    bindings: [
      binding({ name: "RAPH", item: "Q1", links: 2, image: "Raph.jpg" }),
      binding({ name: "raph", item: "Q1", links: 2, image: "Raph.jpg" }),
    ],
  });
  await s.run();
  assert("image_url" in s.saves[0][0]);
  assertEquals(s.logs[0].ambiguous, 0);
});

Deno.test("names are escaped in the SPARQL literal", async () => {
  const s = setup({
    queue: [{ id: "a", name: "Guns N' Roses" }, { id: "b", name: '"Weird Al" Yankovic' }, { id: "c", name: "Back\\slash\r\nLine\u0001" }],
  });
  await s.run();
  const query = s.sparqlQuery();
  assert(query.includes(`"Guns N' Roses"@en "Guns N' Roses"@mul`));
  assert(query.includes(String.raw`"\"Weird Al\" Yankovic"@en`));
  assert(query.includes(String.raw`"Back\\slash\r\nLine\u0001"@mul`));
});

Deno.test("FilePath is decoded, normalized titles map back, the smallest file wins", async () => {
  const s = setup({
    queue: [{ id: "a", name: "Raph" }],
    bindings: [
      binding({ name: "Raph", item: "Q1", links: 3, image: "Zed é.jpg" }),
      binding({ name: "Raph", item: "Q1", links: 3, image: "Ana_x.jpg" }),
    ],
    commons: {
      normalized: [{ from: "File:Ana_x.jpg", to: "File:Ana x.jpg" }],
      large: { "File:Ana x.jpg": goodInfo("Ana_x.jpg") }, small: { "File:Ana x.jpg": smallInfo("Ana_x.jpg") },
    },
  });
  await s.run();
  const titles = new URL(s.commonsCalls()[0].url).searchParams.get("titles");
  assertEquals(titles, "File:Ana_x.jpg");
  assertEquals(s.saves[0][0].image_url, `${UPLOAD}Ana_x.jpg`);
});

Deno.test("credit: HTML and entities are stripped, blanks and long values get fallbacks", async () => {
  const cases: Array<[Record<string, { value: string }>, string]> = [
    [{ Artist: { value: '<a href="x">Raph &amp; Co &#39;PH&#x21;</a>' }, LicenseShortName: { value: "CC BY-SA 4.0" } }, "Raph & Co 'PH! · CC BY-SA 4.0"],
    [{ Artist: { value: "<span></span>" }, LicenseShortName: { value: "" } }, "Wikimedia Commons · Wikimedia Commons licence"],
    [{ Artist: { value: "a".repeat(121) }, LicenseShortName: { value: "b".repeat(61) } }, `${"a".repeat(119)}… · Wikimedia Commons licence`],
    [{ Artist: { value: "a".repeat(120) }, LicenseShortName: { value: "  Public \n domain " } }, `${"a".repeat(120)} · Public domain`],
  ];
  for (const [extmetadata, expected] of cases) {
    const s = single({ commons: { large: { "File:Raph.jpg": goodInfo("Raph.jpg", { extmetadata }) }, small: { "File:Raph.jpg": smallInfo("Raph.jpg") } } });
    await s.run();
    assertEquals(s.saves[0][0].image_credit, expected);
  }
});

Deno.test("credit URL: only a Commons File: page is kept", async () => {
  const s = single({ commons: {
    large: { "File:Raph.jpg": goodInfo("Raph.jpg", { descriptionurl: "https://evil.example/wiki/File:Raph.jpg" }) },
    small: { "File:Raph.jpg": smallInfo("Raph.jpg") },
  } });
  await s.run();
  assertEquals(s.saves[0][0].image_credit_url, null);
});

Deno.test("personality-rights photos are misses, in any case", async () => {
  for (const value of ["personality", "trademarked|Personality"]) {
    const s = single({ commons: {
      large: { "File:Raph.jpg": goodInfo("Raph.jpg", { extmetadata: { Artist: { value: "x" }, LicenseShortName: { value: "y" }, Restrictions: { value } } }) },
      small: { "File:Raph.jpg": smallInfo("Raph.jpg") },
    } });
    await s.run();
    assertEquals(s.saves[0], [{ id: "id1" }]);
    assertEquals(s.logs[0].restricted, 1);
  }
  const ok = single({ commons: {
    large: { "File:Raph.jpg": goodInfo("Raph.jpg", { extmetadata: { Artist: { value: "x" }, LicenseShortName: { value: "y" }, Restrictions: { value: "" } } }) },
    small: { "File:Raph.jpg": smallInfo("Raph.jpg") },
  } });
  await ok.run();
  assert("image_url" in ok.saves[0][0]);
});

Deno.test("a missing page or a foreign-host image is a miss", async () => {
  const missing = single({ commons: { large: { "File:Raph.jpg": "missing" }, small: {} } });
  await missing.run();
  assertEquals(missing.saves[0], [{ id: "id1" }]);
  const foreign = single({ commons: {
    large: { "File:Raph.jpg": goodInfo("Raph.jpg", { thumburl: "https://evil.example/x.jpg" }) }, small: { "File:Raph.jpg": smallInfo("Raph.jpg") },
  } });
  await foreign.run();
  assertEquals(foreign.saves[0], [{ id: "id1" }]);
});

Deno.test("only the thumbnail call missing keeps the photo with a null thumb", async () => {
  const s = single({ commons: { large: { "File:Raph.jpg": goodInfo("Raph.jpg") }, small: { "File:Raph.jpg": "missing" } } });
  await s.run();
  assertEquals(s.saves[0][0].thumb_url, null);
  assertEquals(s.saves[0][0].image_url, `${UPLOAD}Raph.jpg`);
});

Deno.test("failures save nothing, return non-200 and log the step", async () => {
  const cases: Array<[string, Parameters<typeof setup>[0], string]> = [
    ["sparql", { queue: [{ id: "a", name: "Raph" }], sparqlStatus: 429, sparqlHeaders: { "Retry-After": "1000" } }, "sparql"],
    ["timeout", { queue: [{ id: "a", name: "Raph" }], sparqlThrows: true }, "sparql"],
    ["commons 500", { ...singleOptions, commons: { status: 500 } }, "commons-large"],
    ["maxlag", { ...singleOptions, commons: { errorOn: "small" } }, "commons-thumb"],
    ["queue", { queueStatus: 500 }, "artist_metadata_queue"],
  ];
  for (const [label, options, step] of cases) {
    const s = setup(options);
    const response = await s.run();
    assert(response.status !== 200, label);
    assertEquals(s.saves.length, 0, label);
    assertEquals(s.logs.length, 1, label);
    assertEquals([s.logs[0].ok, s.logs[0].step], [false, step], label);
    if (label === "sparql") assertEquals(s.logs[0].retryAfter, "1000");
  }
});

Deno.test("existing photos get stable genre tags without a Commons request", async () => {
  const artist = { name: "Raph", item: "Q1", links: 10, image: "Raph.jpg" };
  const bindings = [" Indie  Rock ", "indie rock", "Rock", "  ", "x".repeat(65)]
    .map((genre) => binding({ ...artist, genre }));
  for (const order of [bindings, [...bindings].reverse()]) {
    const s = setup({ queue: [{ id: "a", name: "Raph", genres_only: true }], bindings: order });
    assertEquals((await s.run()).status, 200);
    assertEquals(s.commonsCalls().length, 0);
    assertEquals([s.logs[0].tagged, s.logs[0].misses], [1, 0]);
    assertEquals(s.saves[0], [{ id: "a", genres_only: true, genres: ["indie rock", "rock"] }]);
  }
});

Deno.test("genres require a unique item even when one namesake has many more sitelinks", async () => {
  const s = setup({
    queue: [{ id: "a", name: "Raph" }, { id: "b", name: "Other" }],
    bindings: [
      binding({ name: "Raph", item: "Q1", links: 100, genre: "rap" }),
      binding({ name: "Raph", item: "Q2", links: 1 }),
      binding({ name: "Other", item: "Q3", links: 1, genre: "jazz" }),
    ],
  });
  await s.run();
  assertEquals(s.saves[0], [{ id: "a" }, { id: "b", genres: ["jazz"] }]);
});
