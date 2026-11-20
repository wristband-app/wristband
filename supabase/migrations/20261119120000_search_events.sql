-- Search-as-you-type for events: partial words ("crim"), typos ("crimsn") and
-- city matches, ranked best match first instead of newest first.
--
-- Additive only: one function plus two trigram indexes. The events table, its
-- columns, the `search` tsvector and RLS are unchanged (import-friendly for the
-- events collaborator). SECURITY INVOKER, so the existing events select
-- policies (anon + authenticated) still decide what a caller can see.

create index if not exists events_venue_name_trgm_idx
  on public.events using gin (venue_name gin_trgm_ops);

create index if not exists events_venue_city_trgm_idx
  on public.events using gin (venue_city gin_trgm_ops);

create or replace function public.search_events(q text, max_results int default 30)
returns setof public.events
language sql
stable
security invoker
set search_path = public, extensions, pg_temp
set pg_trgm.word_similarity_threshold = 0.4
as $$
  with input as (
    select
      btrim(q) as term,
      -- Escape LIKE wildcards so "%" or "_" in the query match literally.
      replace(replace(replace(btrim(q), '\', '\\'), '%', '\%'), '_', '\_') as esc
  )
  select e.*
  from public.events e, input i
  where i.term <> ''
    and (
      e.name ilike '%' || i.esc || '%'
      or e.venue_name ilike '%' || i.esc || '%'
      or e.venue_city ilike '%' || i.esc || '%'
      -- `<%` (word similarity >= the threshold above) keeps every OR branch
      -- index-capable, so the trigram GIN indexes serve the filter.
      or i.term <% e.name
      or i.term <% e.venue_name
      or i.term <% e.venue_city
    )
  order by
    case
      when e.name ilike i.esc || '%' then 0            -- name starts with the query
      when e.name ilike '% ' || i.esc || '%' then 1    -- a later word in the name does
      when e.name ilike '%' || i.esc || '%'
        or e.venue_name ilike '%' || i.esc || '%'
        or e.venue_city ilike '%' || i.esc || '%' then 2
      else 3                                           -- typo / fuzzy match only
    end,
    greatest(
      word_similarity(i.term, e.name),
      word_similarity(i.term, e.venue_name),
      word_similarity(i.term, coalesce(e.venue_city, ''))
    ) desc,
    e.starts_at desc
  limit least(greatest(max_results, 1), 100);
$$;

revoke all on function public.search_events(text, int) from public;
grant execute on function public.search_events(text, int) to anon, authenticated;
