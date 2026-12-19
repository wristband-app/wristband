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
  pickTicketmasterImages,
  seatgeekCategory,
  seatgeekURL,
  setlistSearchURL,
  ticketmasterCategory,
  ticketmasterPrice,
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
    category: null,
    ends_at: null,
    price_min_cents: null,
    price_currency: null,
    image_url: null,
    thumb_url: null,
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
    category: null,
    ends_at: null,
    price_min_cents: null,
    price_currency: null,
    image_url: null,
    thumb_url: null,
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

// ---------- Explore fields ---------------------------------------------------------------

const img = (url: string, ratio: string, width: number, fallback = false) => ({
  url,
  ratio,
  width,
  height: Math.round(width * 9 / 16),
  fallback,
});

Deno.test("Ticketmaster images: 16:9 closest to 1024, thumb is the smallest at least 200 wide", () => {
  const picked = pickTicketmasterImages([
    img("https://i.example/4x3.jpg", "4_3", 305),
    img("https://i.example/640.jpg", "16_9", 640),
    img("https://i.example/1136.jpg", "16_9", 1136),
    img("https://i.example/2048.jpg", "16_9", 2048),
    img("https://i.example/100.jpg", "16_9", 100),
    img("http://i.example/insecure.jpg", "16_9", 1024),
  ]);
  assertEquals(picked, { image_url: "https://i.example/1136.jpg", thumb_url: "https://i.example/4x3.jpg" });
});

Deno.test("Ticketmaster images: no 16:9 uses the widest; fallbacks are skipped", () => {
  assertEquals(
    pickTicketmasterImages([
      img("https://i.example/fallback.jpg", "16_9", 1024, true),
      img("https://i.example/a.jpg", "4_3", 305),
      img("https://i.example/b.jpg", "3_2", 640),
    ]),
    { image_url: "https://i.example/b.jpg", thumb_url: "https://i.example/a.jpg" },
  );
  // Only a tiny image: the thumb falls back to the image itself.
  assertEquals(
    pickTicketmasterImages([img("https://i.example/tiny.jpg", "16_9", 100)]),
    { image_url: "https://i.example/tiny.jpg", thumb_url: "https://i.example/tiny.jpg" },
  );
});

Deno.test("Ticketmaster images: attraction fallback when every event image is a fallback", () => {
  const attraction = [img("https://i.example/artist.jpg", "16_9", 1024)];
  assertEquals(
    pickTicketmasterImages([img("https://i.example/fallback.jpg", "16_9", 1024, true)], attraction),
    { image_url: "https://i.example/artist.jpg", thumb_url: "https://i.example/artist.jpg" },
  );
  assertEquals(
    pickTicketmasterImages([img("https://i.example/fallback.jpg", "16_9", 1024, true)], [img("https://i.example/f2.jpg", "16_9", 1024, true)]),
    { image_url: null, thumb_url: null },
  );
  assertEquals(pickTicketmasterImages(undefined), { image_url: null, thumb_url: null });
});

Deno.test("Ticketmaster category from classifications", () => {
  const c = (segment: string, extra: Record<string, { name: string }> = {}, primary = true) => ({
    primary,
    segment: { name: segment },
    ...extra,
  });
  assertEquals(ticketmasterCategory([c("Music")]), "concert");
  assertEquals(ticketmasterCategory([c("Sports")]), "sports");
  assertEquals(ticketmasterCategory([c("Arts & Theatre")]), "theatre");
  assertEquals(ticketmasterCategory([c("Film")]), null);
  assertEquals(ticketmasterCategory([c("Music", { subGenre: { name: "Folk Festival" } })]), "festival");
  assertEquals(ticketmasterCategory([c("Sports", {}, false), c("Music")]), "concert"); // primary wins
  assertEquals(ticketmasterCategory([c("Music", {}, false), c("Sports", {}, false)]), "concert"); // else the first
  assertEquals(ticketmasterCategory([]), null);
  assertEquals(ticketmasterCategory(undefined), null);
});

Deno.test("Ticketmaster price: lowest valid min in cents with its currency", () => {
  assertEquals(
    ticketmasterPrice([
      { min: 120, currency: "CAD" },
      { min: 45.5, currency: "CAD" },
      { min: -1, currency: "CAD" },
      { min: 10, currency: "cad" },
      { min: "5", currency: "CAD" },
    ]),
    { price_min_cents: 4550, price_currency: "CAD" },
  );
  assertEquals(ticketmasterPrice([{ min: 0, currency: "USD" }]), { price_min_cents: 0, price_currency: "USD" });
  assertEquals(ticketmasterPrice([{ min: 10 }, { currency: "USD" }]), { price_min_cents: null, price_currency: null });
  assertEquals(ticketmasterPrice(undefined), { price_min_cents: null, price_currency: null });
});

Deno.test("Ticketmaster: mapper fills Explore fields and ends_at only when it is not before the start", () => {
  const event = (id: string, end: unknown) => ({
    id,
    name: "Show",
    dates: { start: { dateTime: "2026-12-05T02:00:00Z" }, end: { dateTime: end } },
    classifications: [{ primary: true, segment: { name: "Music" } }],
    priceRanges: [{ min: 79, currency: "CAD" }],
    images: [img("https://i.example/e.jpg", "16_9", 1024)],
    _embedded: { venues: [{ name: "Hall" }] },
  });
  const rows = mapTicketmaster(
    { _embedded: { events: [event("ok", "2026-12-05T05:00:00Z"), event("early", "2026-12-04T05:00:00Z"), event("junk", "soon")] } },
    new Date("2026-12-01T00:00:00Z"),
  );
  assertEquals(rows.map((r) => r.ends_at), ["2026-12-05T05:00:00.000Z", null, null]);
  assertEquals(rows[0].category, "concert");
  assertEquals([rows[0].price_min_cents, rows[0].price_currency], [7900, "CAD"]);
  assertEquals([rows[0].image_url, rows[0].thumb_url], ["https://i.example/e.jpg", "https://i.example/e.jpg"]);
});

Deno.test("SeatGeek category from type and taxonomies", () => {
  assertEquals(seatgeekCategory("concert", [{ name: "concert" }]), "concert");
  assertEquals(seatgeekCategory("music_festival", [{ name: "concert" }]), "festival");
  assertEquals(seatgeekCategory("concert", [{ name: "music_festival" }]), "festival");
  assertEquals(seatgeekCategory("theater", undefined), "theatre");
  assertEquals(seatgeekCategory("broadway", undefined), "theatre");
  assertEquals(seatgeekCategory("nhl", [{ name: "sports" }]), "sports");
  assertEquals(seatgeekCategory("comedy", []), null);
  assertEquals(seatgeekCategory(undefined, undefined), null);
});

Deno.test("SeatGeek: image, price (US only), end time and festivals", () => {
  const event = (id: number, type: string, country: string, extra: Record<string, unknown> = {}) => ({
    id,
    type,
    title: "Show",
    datetime_local: "2026-12-05T19:00:00",
    datetime_utc: "2026-12-06T02:00:00",
    taxonomies: [{ name: "concert" }],
    stats: { lowest_price: 45.5 },
    performers: [{ name: "Act", primary: true, image: "https://i.example/small.jpg", images: { huge: "https://i.example/huge.jpg" } }],
    venue: { name: "Hall", city: "Town", country, location: { lat: 40.1, lon: -74.2 } },
    ...extra,
  });
  const rows = mapSeatGeek({
    events: [
      event(1, "concert", "US", { enddatetime_utc: "2026-12-06T05:00:00" }),
      event(2, "concert", "Canada", { enddatetime_utc: "2026-12-06T01:00:00", performers: [{ name: "Act", image: "http://i.example/x.jpg" }] }),
      event(3, "music_festival", "US", { stats: { lowest_price: null } }),
    ],
  }, new Date("2026-12-01T00:00:00Z"));
  assertEquals(rows.map((r) => r.source_id), ["1", "2", "3"]); // the festival is kept
  assertEquals([rows[0].price_min_cents, rows[0].price_currency], [4550, "USD"]);
  assertEquals([rows[0].image_url, rows[0].thumb_url], ["https://i.example/huge.jpg", "https://i.example/small.jpg"]);
  assertEquals(rows[0].ends_at, "2026-12-06T05:00:00.000Z");
  assertEquals(rows[0].category, "concert");
  assertEquals([rows[1].price_min_cents, rows[1].price_currency], [null, null]); // CA: no currency known
  assertEquals(rows[1].ends_at, null); // ends before it starts
  assertEquals(rows[1].image_url, null); // http is dropped
  assertEquals(rows[2].category, "festival");
  assertEquals([rows[2].name, rows[2].image_url, rows[2].thumb_url], ["Show", null, null]);
  assertEquals([rows[2].price_min_cents, rows[2].price_currency], [null, null]);
});

Deno.test("Ticketmaster preserves complete signed artwork and skips unusable event URLs", () => {
  const signed = "https://i.example/event.jpg?signature=".padEnd(1000, "a");
  const artist = "https://i.example/artist.jpg";
  const attraction = [img(artist, "16_9", 1024)];
  assertEquals(pickTicketmasterImages([img(signed, "16_9", 1024)], attraction).image_url, signed);
  for (const invalid of [signed + "x", "https://", "https://bad host/a.jpg", "https://user:pass@i.example/a.jpg"]) {
    assertEquals(pickTicketmasterImages([img(invalid, "16_9", 1024)], attraction),
      { image_url: artist, thumb_url: artist });
  }
});

Deno.test("SeatGeek keeps only the primary act's distinct photo sizes across repeated imports", () => {
  const standard = "https://i.example/standard.jpg?signature=".padEnd(800, "b");
  const large = "https://i.example/huge.jpg";
  const cases = [
    { image: standard, images: { huge: large } },
    { image: standard, images: { huge: "https://bad host/huge.jpg" } },
    { image: large, images: { huge: large } },
    { image: "http://i.example/a.jpg", images: { huge: large.padEnd(1001, "x") } },
  ];
  const events = cases.map((photos, id) => ({
    ...sgEdmonton.events[0], id,
    performers: [{ name: "Support", image: large }, { name: "Headliner", primary: true, ...photos }],
  }));
  const now = new Date("2026-11-26T00:00:00Z");
  const rows = mapSeatGeek({ events }, now);
  assertEquals(rows.map((r) => [r.image_url, r.thumb_url]), [
    [large, standard], [standard, null], [large, null], [null, null],
  ]);
  assertEquals(mapSeatGeek({ events }, now), rows);
});

Deno.test("Ticketmaster festivals keep the festival title and only use festival artwork", () => {
  const poster = "https://i.example/festival.jpg";
  const festival = {
    id: "festival", name: "Folk Festival",
    classifications: [{ segment: { name: "Music" }, subGenre: { name: "Folk Festival" } }],
    dates: { start: { localDate: "2027-08-08" } },
    _embedded: {
      venues: [{ name: "Park" }],
      attractions: [{ name: "First Act", images: [img("https://i.example/act.jpg", "16_9", 1024)] }],
    },
  };
  const events = [festival, { ...festival, id: "with-poster", images: [img(poster, "16_9", 1024)] }];
  const rows = mapTicketmaster({ _embedded: { events } }, new Date("2026-12-01T00:00:00Z"));
  assertEquals(rows.map((row) => [row.name, row.image_url, row.thumb_url]), [
    ["Folk Festival", null, null],
    ["Folk Festival", poster, poster],
  ]);
});

Deno.test("Ticketmaster keeps distinct music labels, ignoring placeholders and non-music genres", () => {
  const music = (genre: unknown, subGenre: unknown) => ({
    segment: { name: "Music" }, genre: { name: genre }, subGenre: { name: subGenre },
  });
  const event = {
    id: "tm-genres", name: "Show", dates: { start: { dateTime: "2026-12-05T02:00:00Z" } },
    _embedded: { venues: [{ name: "Hall" }] },
    classifications: [
      music("Rock", " Indie  Rock "), music("rock", "Undefined"), music("Other", 42),
      music("x".repeat(65), null), { segment: { name: "Sports" }, genre: { name: "Hockey" } },
    ],
  };
  const rows = mapTicketmaster({ _embedded: { events: [event] } }, new Date("2026-12-01T00:00:00Z"));
  assertEquals(rows[0].genres, ["rock", "indie rock"]);
});
