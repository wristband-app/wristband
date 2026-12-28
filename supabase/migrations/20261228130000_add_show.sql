-- Let people add a past show we don't have, instead of asking us to and waiting.
--
-- Clients still cannot write public.events: add_show() is the only way in. It returns the show we
-- already have when there is one (same matching as ingest_events), so a later import merges too.
-- Who added a show is kept in event_requests, which clients cannot read. events is readable by
-- everyone, and naming the adder there would give away where an "Only me" wristband came from.
create or replace function public.add_show(p_name text, p_venue text, p_city text, p_date date)
returns setof public.events
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := (select auth.uid());
  v_name    text := btrim(regexp_replace(p_name, '\s+', ' ', 'g'));
  v_venue   text := btrim(regexp_replace(p_venue, '\s+', ' ', 'g'));
  v_city    text := btrim(regexp_replace(p_city, '\s+', ' ', 'g'));
  v_noon    timestamptz := (p_date + time '12:00') at time zone 'utc'; -- as setlist.fm shows, which have no time either
  v_request uuid;
  v_id      uuid;
begin
  if v_uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  -- One day of slack: tonight's date in Auckland is tomorrow's in UTC.
  if coalesce(char_length(v_name) not between 1 and 100 or char_length(v_venue) not between 1 and 200
              or char_length(v_city) not between 1 and 120 or (v_name || v_venue || v_city) ~ '[[:cntrl:]]'
              or p_date not between date '1900-01-01' and (now() at time zone 'utc')::date + 1, true) then
    raise exception 'invalid_show' using errcode = '22023';
  end if;
  if public.contains_blocked_term(v_name) or public.contains_blocked_term(v_venue)
     or public.contains_blocked_term(v_city) then
    raise exception 'objectionable_content' using errcode = '23514';
  end if;

  -- Two friends adding the same night at once get one show.
  perform pg_advisory_xact_lock(hashtextextended(lower(v_name) || p_date::text, 0));

  select e.id into v_id
    from public.events e
   where lower(coalesce(e.artist_name, e.name)) = lower(v_name)
     and (e.local_date = p_date
          or (e.local_date is null
              and e.starts_at between v_noon - interval '18 hours' and v_noon + interval '18 hours'))
     and (lower(e.venue_name) = lower(v_venue) or lower(e.venue_city) = lower(v_city))
   order by lower(e.venue_name) = lower(v_venue) desc, e.id
   limit 1;

  if v_id is null then
    if (select count(*) from public.event_requests r
         where r.user_id = v_uid and r.status = 'added' and r.created_at > now() - interval '1 day') >= 50 then
      raise exception 'show_limit' using errcode = '53400';
    end if;
    insert into public.event_requests (user_id, query, status)
      values (v_uid, concat_ws(' · ', v_name, v_venue, v_city, p_date), 'added')
      returning id into v_request;
    -- artist_name only when we already know the artist, so a typo can't become an artist for everyone.
    insert into public.events (name, venue_name, venue_city, starts_at, local_date, source, source_id, artist_name)
      values (v_name, v_venue, v_city, v_noon, p_date, 'user', v_request::text,
              (select a.name from public.artists a where a.name_key = lower(v_name)))
      returning id into v_id;
  end if;

  return query select e.* from public.events e where e.id = v_id;
end;
$$;

revoke all on function public.add_show(text, text, text, date) from public, anon;
grant execute on function public.add_show(text, text, text, date) to authenticated;
