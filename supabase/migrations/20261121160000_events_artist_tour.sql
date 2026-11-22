-- DF-1: optional artist and tour on a show, for the Discover feed (#130) and the
-- Event detail Follow toggle (#129). Additive only: two nullable columns, two
-- shape checks, one index. RLS, policies, grants, search_events and the
-- (source, source_id) import key are unchanged. Clients still cannot write events;
-- the event-data collaborator fills these with the service role.
alter table public.events
  add column artist_name text,
  add column tour_name   text;

alter table public.events
  add constraint events_artist_name_shape check (
    artist_name is null or (
      artist_name = btrim(artist_name)
      and char_length(artist_name) between 1 and 100
      and artist_name !~ '[[:cntrl:]]'
    )
  ),
  add constraint events_tour_name_shape check (
    tour_name is null or (
      tour_name = btrim(tour_name)
      and char_length(tour_name) between 1 and 100
      and tour_name !~ '[[:cntrl:]]'
    )
  );

-- Case-insensitive match against favourite_artists.artist_name (#130).
create index events_artist_name_lower_idx
  on public.events (lower(artist_name));

comment on column public.events.artist_name is
  'Headline artist, free text (no FK). Matched case-insensitively to favourite_artists.artist_name. Null for festivals/unknown. Trimmed, 1-100 chars, no control chars.';
comment on column public.events.tour_name is
  'Optional tour name shown on Event detail. Free text, no tours table. Same shape rule as artist_name.';
