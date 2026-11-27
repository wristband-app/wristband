import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  dedupe,
  geohash,
  luceneEscape,
  mapMusicBrainz,
  mapSeatGeek,
  mapSetlist,
  mapTicketmaster,
  musicbrainzURL,
  pickSetlistCity,
  seatgeekURL,
  setlistSearchURL,
  ticketmasterURL,
  tourFromTitle,
} from "./sources.ts";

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
    artist_name: "Arkells",
    tour_name: null,
    venue_region: null,
    venue_country: null,
    venue_lat: null,
    venue_lng: null,
    local_date: "2026-11-25",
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

// Trimmed from a real Discovery response for Edmonton (2026-11-26).
const tmEdmonton = {
  _embedded: {
    events: [{
      id: "1778v0G6u1Phy40",
      name: "Amanda Marshall - The Dirty 30 Tour",
      url: "https://www.ticketmaster.ca/event/1778",
      dates: { start: { localDate: "2026-11-26", localTime: "19:30:00", dateTime: "2026-11-27T01:30:00Z" } },
      _embedded: {
        venues: [{
          name: "Northern Alberta Jubilee Auditorium",
          city: { name: "Edmonton" },
          state: { name: "Alberta", stateCode: "AB" },
          country: { countryCode: "CA" },
          location: { longitude: "-113.52620430", latitude: "53.52289020" },
        }],
        attractions: [{ name: "Amanda Marshall" }, { name: "Kellie Loder" }],
      },
    }],
  },
};

Deno.test("Ticketmaster: headliner, tour, region, country, coordinates and local date", () => {
  const [row] = mapTicketmaster(tmEdmonton, new Date("2026-11-26T00:00:00Z"));
  assertEquals(row.name, "Amanda Marshall - The Dirty 30 Tour"); // two acts: event name
  assertEquals(row.artist_name, "Amanda Marshall");
  assertEquals(row.tour_name, "The Dirty 30 Tour");
  assertEquals([row.venue_region, row.venue_country], ["AB", "CA"]);
  assertEquals([row.venue_lat, row.venue_lng], [53.5228902, -113.5262043]);
  assertEquals(row.local_date, "2026-11-26"); // the local day, not the UTC one
});

// Trimmed from a real SeatGeek /2/events response for Edmonton (2026-11-26).
const sgEdmonton = {
  meta: { total: 127, page: 1, per_page: 100 },
  events: [
    {
      id: 18208299,
      type: "concert",
      title: "GWAR with Midnight, Mac Sabbath and Atomic Rule",
      url: "https://seatgeek.com/gwar-tickets/edmonton-canada-midway-edmonton-2026-11-27-6-pm/concert/18208299",
      datetime_local: "2026-11-27T18:00:00",
      datetime_utc: "2026-11-28T01:00:00",
      datetime_tbd: false,
      performers: [{ name: "GWAR", primary: true }, { name: "Midnight" }, { name: "Mac Sabbath" }],
      venue: { name: "Midway - Edmonton", city: "Edmonton", state: "AB", country: "Canada", location: { lat: 53.4985, lon: -113.497 } },
    },
    {
      id: 1,
      type: "concert",
      title: "Amanda Marshall",
      url: "https://seatgeek.com/x",
      datetime_local: "2026-11-26T19:30:00",
      datetime_utc: "2026-11-27T02:30:00",
      performers: [{ name: "Amanda Marshall", primary: true }],
      venue: { name: "Northern Alberta Jubilee Auditorium", city: "Edmonton", state: "AB", country: "Canada", location: { lat: 53.52, lon: -113.53 } },
    },
    { id: 2, type: "sports", title: "Oilers", datetime_utc: "2026-11-27T02:00:00", venue: { name: "Rogers Place" } },
  ],
};

Deno.test("SeatGeek: concerts only, headliner, UTC time, local date, coordinates", () => {
  const rows = mapSeatGeek(sgEdmonton, new Date("2026-11-26T00:00:00Z"));
  assertEquals(rows.map((r) => r.source_id), ["18208299", "1"]);
  assertEquals(rows[0].name, "GWAR with Midnight, Mac Sabbath and Atomic Rule");
  assertEquals(rows[0].artist_name, "GWAR");
  assertEquals(rows[0].starts_at, "2026-11-28T01:00:00.000Z");
  assertEquals(rows[0].local_date, "2026-11-27");
  assertEquals([rows[0].venue_country, rows[0].venue_region, rows[0].venue_lat], ["CA", "AB", 53.4985]);
  assertEquals(rows[1].name, "Amanda Marshall"); // single performer names the show
});

// Trimmed from a real setlist.fm /search/setlists response for Edmonton (2026-11-26).
const slEdmonton = {
  total: 10000,
  page: 1,
  itemsPerPage: 20,
  setlist: [
    {
      id: "63b1a2f3",
      eventDate: "27-11-2026",
      url: "https://www.setlist.fm/setlist/midnight/2026/midway-music-hall-edmonton-ab-canada-63b1a2f3.html",
      artist: { name: "Midnight" },
      tour: { name: "Satanic Royalty 15th Anniversary World Tour" },
      venue: {
        name: "Midway Music Hall",
        city: { name: "Edmonton", state: "Alberta", stateCode: "AB", coords: { lat: 53.550135939, long: -113.468712219 }, country: { code: "CA" } },
      },
    },
    { id: "bad-date", eventDate: "2026-11-27", artist: { name: "X" }, venue: { name: "Y" } },
  ],
};

Deno.test("setlist.fm: artist is the show, city coordinates, tour, dd-MM-yyyy dates", () => {
  const rows = mapSetlist(slEdmonton, new Date("2026-11-26T00:00:00Z"));
  assertEquals(rows.length, 1);
  assertEquals(rows[0], {
    name: "Midnight",
    venue_name: "Midway Music Hall",
    venue_city: "Edmonton",
    starts_at: "2026-11-27T12:00:00Z",
    source: "setlistfm",
    source_id: "63b1a2f3",
    source_url: "https://www.setlist.fm/setlist/midnight/2026/midway-music-hall-edmonton-ab-canada-63b1a2f3.html",
    artist_name: "Midnight",
    tour_name: "Satanic Royalty 15th Anniversary World Tour",
    venue_region: "AB",
    venue_country: "CA",
    venue_lat: 53.550135939,
    venue_lng: -113.468712219,
    local_date: "2026-11-27",
  });
});

Deno.test("setlist.fm city pick: exact name in the right province, accents ignored", () => {
  // Real response: "Beaumont" came first for a search on "Edmonton".
  const cities = {
    cities: [
      { id: "5896522", name: "Beaumont", stateCode: "AB" },
      { id: "5946768", name: "Edmonton", stateCode: "AB" },
      { id: "6325494", name: "Québec", stateCode: "QC" },
      { id: "1", name: "London", stateCode: "ENG" },
      { id: "2", name: "London", stateCode: "ON" },
    ],
  };
  assertEquals(pickSetlistCity(cities, "Edmonton", "AB"), "5946768");
  assertEquals(pickSetlistCity(cities, "Quebec City", "QC"), "6325494");
  assertEquals(pickSetlistCity(cities, "London", "ON"), "2");
  assertEquals(pickSetlistCity(cities, "Edmonton", "BC"), null);
  assertEquals(pickSetlistCity(null, "Edmonton", "AB"), null);
});

Deno.test("URLs and helpers for the new sources", () => {
  const sl = new URL(setlistSearchURL({ cityId: "5946768", year: 2015 }, 3));
  assertEquals([sl.searchParams.get("cityId"), sl.searchParams.get("year"), sl.searchParams.get("p")], ["5946768", "2015", "3"]);
  const sg = new URL(seatgeekURL("ID", { lat: 53.5, lon: -113.5, rangeMi: 22 }, 2));
  assertEquals([sg.searchParams.get("range"), sg.searchParams.get("taxonomies.name"), sg.searchParams.get("page")], ["22mi", "concert", "2"]);
  const tm = new URL(ticketmasterURL("K", { geoPoint: "c3x29j", radiusKm: 35, startDateTime: "2026-12-01T00:00:00Z" }));
  assertEquals([tm.searchParams.get("geoPoint"), tm.searchParams.get("radius"), tm.searchParams.get("unit")], ["c3x29j", "35", "km"]);
  assertEquals(geohash(57.64911, 10.40744, 11), "u4pruydqqvj"); // the canonical geohash example
  assertEquals(tourFromTitle("Arkells - Big Feelings Tour"), "Big Feelings Tour");
  assertEquals(tourFromTitle("Paul Woida - with Special Guest"), null);
});
