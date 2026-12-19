// artist-photos: gives photo-less artists a photo from Wikidata + Wikimedia Commons, every 20 minutes.
//
// Each run looks up 50 photo candidates and up to 10 additional artists due for genre refresh on
// Wikidata (items with a MusicBrainz artist ID whose en/mul label equals the name), fetches the
// Commons photo and credit, and saves those alongside genre labels with public.artist_metadata_save
// (which only fills artists that still have no image, so Ticketmaster photos always win).
// 1 SPARQL POST + 2 Commons GETs per run, sequential. If any upstream call fails nothing is saved.
//
// Called by pg_cron (20261205120200_artist_photos_schedule.sql) with `x-harvest-secret`; JWT
// verification is off for this function (config.toml).
// Secrets: HARVEST_SECRET, MB_USER_AGENT (Wikimedia's User-Agent policy wants a contact in it).

import { restHeaders, sameSecret, serviceKey } from "../_shared/service.ts";

export type PhotoDeps = {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  now: () => number;
  log: (entry: Record<string, unknown>) => void;
};

const BATCH = 50;
const MIN_NAME = 2;
const LARGE_W = 1280;
const THUMB_W = 330;
const SITELINK_RATIO = 5;
const SITELINK_FLOOR = 5;
const SPARQL_TIMEOUT_MS = 30_000;
const CALL_TIMEOUT_MS = 10_000;
const AUTHOR_MAX = 120;
const LICENSE_MAX = 60;
const SPARQL_URL = "https://query.wikidata.org/sparql";
const COMMONS_URL = "https://commons.wikimedia.org/w/api.php";
const WIKIMEDIA_HOST = /^https:\/\/(upload|thumb)\.wikimedia\.org\//;
const COMMONS_FILE_PAGE = /^https:\/\/commons\.wikimedia\.org\/wiki\/File:/;

type Queued = { id: string; name: string; genres_only: boolean };
type Candidate = { links: number; files: string[]; genres: Set<string> };
type SparqlBinding = {
  name?: { value: string };
  item?: { value: string };
  links?: { value: string };
  image?: { value: string };
  genre?: { value: string };
};
type Page = {
  title: string;
  missing?: boolean;
  imageinfo?: Array<{
    thumburl?: string;
    url?: string;
    descriptionurl?: string;
    extmetadata?: Record<string, { value?: string }>;
  }>;
};
type Photo = { image_url: string; thumb_url: string | null; image_credit: string; image_credit_url: string | null };

class StepError extends Error {
  constructor(readonly step: string, readonly status: number, message: string, readonly retryAfter: string | null = null) {
    super(message);
  }
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

const sparqlLiteral = (name: string) => JSON.stringify(name);

const ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', nbsp: " " };

/** Plain text from a Commons metadata value: tags stripped, entities decoded, whitespace collapsed. */
function clean(value: string | undefined): string {
  return (value ?? "")
    .replace(/<[^>]*>/g, "")
    .replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, body: string) => {
      if (body[0] === "#") {
        const code = body[1].toLowerCase() === "x" ? parseInt(body.slice(2), 16) : parseInt(body.slice(1), 10);
        try {
          return String.fromCodePoint(code);
        } catch {
          return " ";
        }
      }
      return ENTITIES[body.toLowerCase()] ?? whole;
    })
    .replace(/[\u0000-\u001f\u007f-\u009f]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

const cap = (text: string, max: number) => (text.length > max ? `${text.slice(0, max - 1).trimEnd()}…` : text);

function creditText(artist: string | undefined, licence: string | undefined): string {
  const author = clean(artist);
  const license = clean(licence);
  return `${author ? cap(author, AUTHOR_MAX) : "Wikimedia Commons"} · ${
    license && license.length <= LICENSE_MAX ? license : "Wikimedia Commons licence"
  }`;
}

/** "…/Special:FilePath/Raph%20PH.jpg" becomes "File:Raph PH.jpg". */
function fileTitle(url: string): string | null {
  const tail = url.split("/Special:FilePath/")[1];
  if (!tail) return null;
  try {
    return `File:${decodeURIComponent(tail.split("?")[0])}`;
  } catch {
    return null;
  }
}

/** Picks the Wikidata item for one name, or null. One item wins; namesakes need a dominant sitelink count. */
function pickFile(candidates: Map<string, Candidate>): { file: string | null; ambiguous: boolean } {
  const items = [...candidates.values()];
  if (items.length === 0) return { file: null, ambiguous: false };
  let chosen = items[0];
  if (items.length > 1) {
    items.sort((a, b) => b.links - a.links);
    if (!(items[0].links >= SITELINK_FLOOR && items[0].links >= SITELINK_RATIO * items[1].links)) {
      return { file: null, ambiguous: true };
    }
    chosen = items[0];
  }
  return { file: chosen.files.length ? [...chosen.files].sort()[0] : null, ambiguous: false };
}

export function makeHandler(deps: PhotoDeps): (request: Request) => Promise<Response> {
  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    const expected = deps.env("HARVEST_SECRET");
    if (!expected || !(await sameSecret(request.headers.get("x-harvest-secret") ?? "", expected))) {
      return json(401, { error: "unauthorized" });
    }
    const baseURL = deps.env("SUPABASE_URL");
    const key = serviceKey(deps.env);
    const userAgent = deps.env("MB_USER_AGENT");
    if (!baseURL || !key || !userAgent) return json(500, { error: "not_configured" });

    const started = deps.now();
    const timed = (step: string, url: string, init: RequestInit, timeoutMs: number) =>
      deps.fetch(url, { ...init, signal: AbortSignal.timeout(timeoutMs) }).catch((error) => {
        throw new StepError(step, 0, String(error));
      });

    async function rpc<T>(name: string, args: Record<string, unknown>): Promise<T> {
      const response = await timed(name, `${baseURL}/rest/v1/rpc/${name}`, {
        method: "POST",
        headers: restHeaders(key!),
        body: JSON.stringify(args),
      }, CALL_TIMEOUT_MS);
      const text = await response.text();
      if (!response.ok) throw new StepError(name, 500, `HTTP ${response.status} ${text.slice(0, 200)}`);
      return (text ? JSON.parse(text) : null) as T;
    }

    async function upstreamJSON(step: string, url: string, init: RequestInit, timeoutMs: number): Promise<unknown> {
      const response = await timed(step, url, init, timeoutMs);
      const text = await response.text();
      if (!response.ok) {
        // shortcut: Retry-After is logged, not honoured; the 20-minute schedule outlasts the 1,000 s seen live. Honour it if a longer one shows up in logs.
        throw new StepError(step, response.status, `HTTP ${response.status}`, response.headers.get("Retry-After"));
      }
      try {
        return JSON.parse(text);
      } catch {
        throw new StepError(step, 502, "bad JSON");
      }
    }

    async function commons(step: string, titles: string[], extra: string): Promise<Page[]> {
      const url = `${COMMONS_URL}?action=query&format=json&formatversion=2&maxlag=5&prop=imageinfo&titles=${
        encodeURIComponent(titles.join("|"))
      }${extra}`;
      const body = await upstreamJSON(step, url, { headers: { "User-Agent": userAgent! } }, CALL_TIMEOUT_MS) as {
        error?: { code?: string; info?: string };
        query?: { normalized?: Array<{ from: string; to: string }>; pages?: Page[] };
      };
      if (body?.error) throw new StepError(step, 502, `${body.error.code ?? "error"}: ${body.error.info ?? ""}`);
      // Map each page back to the title we asked for.
      const back = new Map((body?.query?.normalized ?? []).map((n) => [n.to, n.from]));
      return (body?.query?.pages ?? []).map((page) => ({ ...page, title: back.get(page.title) ?? page.title }));
    }

    try {
      const queue = (await rpc<Queued[] | null>("artist_metadata_queue", { p_limit: BATCH })) ?? [];
      if (queue.length === 0) {
        deps.log({ fn: "artist-photos", ok: true, checked: 0, ms: deps.now() - started });
        return json(200, { checked: 0 });
      }

      // ---- Wikidata: names -> items with a MusicBrainz artist ID ----
      const searchable = queue.filter((a) => a.name.trim().length >= MIN_NAME);
      const names = [...new Set(searchable.map((a) => a.name.trim()))];
      const byName = new Map<string, Map<string, Candidate>>();
      let sparqlMs = 0;
      if (names.length > 0) {
        const values = names.map((n) => `${sparqlLiteral(n)}@en ${sparqlLiteral(n)}@mul`).join(" ");
        const query = `SELECT ?name ?item ?links ?image ?genre WHERE {
  hint:Query hint:optimizer "None" .
  VALUES ?name { ${values} }
  ?item rdfs:label ?name .
  ?item wdt:P434 [] .
  ?item wikibase:sitelinks ?links .
  OPTIONAL { ?item wdt:P18 ?image }
  OPTIONAL {
    ?item wdt:P136 ?style .
    ?style rdfs:label ?genre .
    FILTER(LANG(?genre) = "en")
  }
}`;
        const sparqlStart = deps.now();
        const result = await upstreamJSON("sparql", SPARQL_URL, {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded",
            Accept: "application/sparql-results+json",
            "User-Agent": userAgent,
          },
          body: new URLSearchParams({ query }).toString(),
        }, SPARQL_TIMEOUT_MS) as { results?: { bindings?: SparqlBinding[] } };
        sparqlMs = deps.now() - sparqlStart;
        for (const binding of result?.results?.bindings ?? []) {
          const name = binding.name?.value?.toLowerCase();
          const item = binding.item?.value;
          if (!name || !item) continue;
          const candidates = byName.get(name) ?? new Map<string, Candidate>();
          const candidate = candidates.get(item) ?? { links: Number(binding.links?.value) || 0, files: [], genres: new Set<string>() };
          const genre = binding.genre?.value?.normalize("NFC").trim().replace(/\s+/gu, " ").toLowerCase();
          if (genre && genre.length <= 64 && !/\p{Cc}/u.test(genre)) candidate.genres.add(genre);
          const file = binding.image?.value ? fileTitle(binding.image.value) : null;
          if (file && !candidate.files.includes(file)) candidate.files.push(file);
          candidates.set(item, candidate);
          byName.set(name, candidates);
        }
      }

      let ambiguous = 0;
      const fileFor = new Map<string, string>(); // queued artist id -> Commons file title
      for (const artist of searchable) {
        if (artist.genres_only) continue;
        const pick = pickFile(byName.get(artist.name.trim().toLowerCase()) ?? new Map());
        if (pick.ambiguous) ambiguous++;
        if (pick.file) fileFor.set(artist.id, pick.file);
      }

      // ---- Commons: image, credit, thumbnail ----
      const photos = new Map<string, Photo>(); // by file title
      let restricted = 0;
      const titles = [...new Set(fileFor.values())];
      if (titles.length > 0) {
        const large = await commons(
          "commons-large",
          titles,
          `&iiprop=url|extmetadata&iiurlwidth=${LARGE_W}&iiextmetadatafilter=Artist|LicenseShortName|Restrictions`,
        );
        const small = await commons("commons-thumb", titles, `&iiprop=url&iiurlwidth=${THUMB_W}`);
        const thumbs = new Map(small.map((p) => [p.title, p.imageinfo?.[0]?.thumburl]));
        for (const page of large) {
          const info = page.imageinfo?.[0];
          if (page.missing || !info?.thumburl || !WIKIMEDIA_HOST.test(info.thumburl)) continue;
          if (/personality/i.test(info.extmetadata?.Restrictions?.value ?? "")) {
            restricted++;
            continue;
          }
          const thumb = thumbs.get(page.title);
          photos.set(page.title, {
            image_url: info.thumburl,
            thumb_url: thumb && WIKIMEDIA_HOST.test(thumb) ? thumb : null,
            image_credit: creditText(info.extmetadata?.Artist?.value, info.extmetadata?.LicenseShortName?.value),
            image_credit_url: info.descriptionurl && COMMONS_FILE_PAGE.test(info.descriptionurl) ? info.descriptionurl : null,
          });
        }
      }

      // ---- Save: exactly one entry per queued artist ----
      const rows = queue.map((artist) => {
        const photo = photos.get(fileFor.get(artist.id) ?? "");
        // A popular namesake can win a photo, but cannot establish a genre match.
        const matches = byName.get(artist.name.trim().toLowerCase());
        const match = matches?.size === 1 ? matches.values().next().value : undefined;
        const genres = match ? [...match.genres].sort() : [];
        return {
          id: artist.id, ...photo,
          ...(artist.genres_only && { genres_only: true }),
          ...(genres.length > 0 && { genres }),
        };
      });
      await rpc("artist_metadata_save", { p_rows: rows });

      const found = rows.filter((r) => "image_url" in r).length;
      const checked = queue.filter((artist) => !artist.genres_only).length;
      deps.log({
        fn: "artist-photos", ok: true, checked, photos: found, misses: checked - found,
        tagged: rows.filter((r) => r.genres?.length).length,
        ambiguous, restricted, sparqlMs, ms: deps.now() - started,
      });
      return json(200, { checked, photos: found });
    } catch (error) {
      const failure = error instanceof StepError ? error : new StepError("unknown", 0, String(error));
      deps.log({
        fn: "artist-photos", ok: false, step: failure.step, status: failure.status,
        retryAfter: failure.retryAfter, error: failure.message,
      });
      return json(failure.status === 500 ? 500 : 502, { error: "failed", step: failure.step });
    }
  };
}
