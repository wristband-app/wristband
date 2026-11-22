import { assert, assertEquals } from "jsr:@std/assert@1";
import { dedupe, luceneEscape, mapMusicBrainz, mapTicketmaster, musicbrainzURL, ticketmasterURL } from "./sources.ts";

// Trimmed from real Discovery API responses (2026-11-21).
const tmBody = {
  _embedded: {
    events: [
      {
        id: "1Ad7Z_3GkRplH-m",
        name: 'Arkells "Between Us" Tour',
        url: "https://www.ticketmaster.ca/arkells-between-us-tour-ottawa-ontario-11-25-2026/event/3100652BD6AFC86E",
        dates: { start: { localDate: "2026-11-25", dateTime: "2026-11-26T00:00:00Z" }, status: { code: "onsale" } },
        _embedded: { venues: [{ name: "The 27 Club", city: { name: "Ottawa" } }], attractions: [{ name: "Arkells" }] },
      },
      {
        id: "fest-1",
        name: "Folk Fest 2027",
        url: "http://insecure.example/folk",
        dates: { start: { localDate: "2027-08-08" } },
        _embedded: { venues: [{ name: "Gallagher Park", city: { name: "Edmonton" } }], attractions: [{ name: "A" }, { name: "B" }] },
      },
      { id: "no-venue", name: "Nowhere", dates: { start: { dateTime: "2026-12-01T03:00:00Z" } } },
      {
        id: "cancelled",
        name: "Gone",
        dates: { start: { dateTime: "2026-12-01T03:00:00Z" }, status: { code: "cancelled" } },
        _embedded: { venues: [{ name: "Venue" }] },
      },
      { id: "tba", name: "Soon", dates: { start: {} }, _embedded: { venues: [{ name: "Venue" }] } },
    ],
  },
};

// Trimmed from a real MusicBrainz /ws/2/event search (2026-11-21).
const mbBody = {
  events: [
    {
      id: "c94fbc6a-b4a6-4f4e-a615-0d60f74f5961",
      type: "Concert",
      name: "The Big Feelings Tour: Calgary",
      "life-span": { begin: "2024-11-02", end: "2024-11-02" },
      relations: [
        { type: "main performer", artist: { name: "Arkells" } },
        { type: "held at", place: { name: "Scotiabank Saddledome" } },
      ],
    },
    {
      id: "festival-id",
      name: "Big Sky Weekend 2019",
      "life-span": { begin: "2019-07-12" },
      relations: [
        { type: "main performer", artist: { name: "One" } },
        { type: "main performer", artist: { name: "Two" } },
        { type: "held at", place: { name: "Prince's Island Park" } },
      ],
    },
    { id: "no-place", name: "Somewhere", "life-span": { begin: "2020-01-01" }, relations: [] },
    { id: "year-only", name: "Vague", "life-span": { begin: "1999" }, relations: [{ type: "held at", place: { name: "Hall" } }] },
    { id: "cancelled", name: "Off", cancelled: true, "life-span": { begin: "2020-01-01" }, relations: [{ type: "held at", place: { name: "Hall" } }] },
  ],
};

Deno.test("Ticketmaster: single headliner names the show, multi-act keeps the event name", () => {
  const rows = mapTicketmaster(tmBody);
  assertEquals(rows.length, 2);
  assertEquals(rows[0], {
    name: "Arkells",
    venue_name: "The 27 Club",
    venue_city: "Ottawa",
    starts_at: "2026-11-26T00:00:00.000Z",
    source: "ticketmaster",
    source_id: "1Ad7Z_3GkRplH-m",
    source_url: "https://www.ticketmaster.ca/arkells-between-us-tour-ottawa-ontario-11-25-2026/event/3100652BD6AFC86E",
  });
  assertEquals(rows[1].name, "Folk Fest 2027");
  assertEquals(rows[1].starts_at, "2027-08-08T12:00:00Z"); // date-only → noon UTC
  assertEquals(rows[1].source_url, null); // only https links are kept
});

Deno.test("Ticketmaster: tolerates junk", () => {
  assertEquals(mapTicketmaster(null), []);
  assertEquals(mapTicketmaster({ _embedded: { events: "nope" } }), []);
  assertEquals(mapTicketmaster({ page: { totalElements: 0 } }), []);
});

Deno.test("MusicBrainz: past shows with a venue and a full date", () => {
  const rows = mapMusicBrainz(mbBody);
  assertEquals(rows.map((r) => r.source_id), ["c94fbc6a-b4a6-4f4e-a615-0d60f74f5961", "festival-id"]);
  assertEquals(rows[0].name, "Arkells");
  assertEquals(rows[0].venue_name, "Scotiabank Saddledome");
  assertEquals(rows[0].venue_city, null);
  assertEquals(rows[0].starts_at, "2024-11-02T12:00:00Z");
  assertEquals(rows[0].source_url, "https://musicbrainz.org/event/c94fbc6a-b4a6-4f4e-a615-0d60f74f5961");
  assertEquals(rows[1].name, "Big Sky Weekend 2019");
});

Deno.test("URLs: user text can't change the query", () => {
  const tm = new URL(ticketmasterURL("KEY", { keyword: "AC/DC & friends" }));
  assertEquals(tm.searchParams.get("keyword"), "AC/DC & friends");
  assertEquals(tm.searchParams.get("classificationName"), "music");
  const city = new URL(ticketmasterURL("KEY", { city: "Edmonton", countryCode: "CA" }, 1, 200));
  assertEquals(city.searchParams.get("city"), "Edmonton");
  assertEquals(city.searchParams.get("page"), "1");
  assertEquals(luceneEscape('AC/DC (live) "x"'), 'AC\\/DC \\(live\\) \\"x\\"');
  const mb = new URL(musicbrainzURL("Guns N' Roses: live"));
  assert(mb.searchParams.get("query")!.startsWith("Guns N' Roses\\: live AND (type:Concert"));
});

Deno.test("dedupe keeps one row per source id", () => {
  const [row] = mapTicketmaster(tmBody);
  const rows = dedupe([row, { ...row, name: "Newer" }, { ...row, source: "musicbrainz" }]);
  assertEquals(rows.length, 2);
  assertEquals(rows[0].name, "Newer");
});

Deno.test("implausible years are dropped", () => {
  const event = (id: string, date: string) => ({
    id,
    name: "Show",
    dates: { start: { dateTime: date } },
    _embedded: { venues: [{ name: "Hall" }] },
  });
  const rows = mapTicketmaster({
    _embedded: { events: [event("a", "1949-12-31T00:00:00Z"), event("b", "1950-01-01T12:00:00Z"), event("c", "2099-01-01T00:00:00Z")] },
  }, new Date("2026-11-21T00:00:00Z"));
  assertEquals(rows.map((r) => r.source_id), ["b"]);
});
