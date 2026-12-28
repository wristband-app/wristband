-- Launch audit fixes: replies are moderated like notes and can be reported, clients can't choose
-- a wristband's created_at, free text has a length, bursts are limited, and the feed counts likes
-- and replies in SQL.

-- ---------- wristbands: clients set only what the app sends ------------------------------
-- created_at orders the feed. A client that could set it could pin itself to the top.
revoke insert on public.wristbands from anon, authenticated;
grant insert (user_id, event_id, score, note, visibility) on public.wristbands to authenticated;

-- ---------- replies: same word filter as notes -------------------------------------------
alter table public.wristband_replies add column hidden boolean not null default false;

create or replace function public.flag_hidden_reply()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.hidden := public.contains_blocked_term(new.body);
  return new;
end;
$$;

revoke all on function public.flag_hidden_reply() from public, anon, authenticated;

create trigger wristband_replies_flag_hidden
  before insert or update of body on public.wristband_replies
  for each row execute function public.flag_hidden_reply();

update public.wristband_replies set hidden = true where public.contains_blocked_term(body);

revoke insert on public.wristband_replies from authenticated;
grant insert (wristband_id, user_id, body) on public.wristband_replies to authenticated;

-- A hidden reply still shows to its author, like a hidden note.
alter policy "wristband_replies select visible" on public.wristband_replies
  using (
    (not hidden or user_id = (select auth.uid()))
    and exists (select 1 from public.wristbands w where w.id = wristband_replies.wristband_id)
    and not public.is_blocked_with(user_id)
  );

-- ---------- reports can point at a reply --------------------------------------------------
alter table public.reports
  add column reply_id uuid references public.wristband_replies(id) on delete set null;
grant insert (reply_id) on public.reports to authenticated;

-- Deleting an account, wristband or reply looks these up.
create index reports_reported_user_idx on public.reports (reported_user_id);
create index reports_wristband_idx on public.reports (wristband_id) where wristband_id is not null;
create index reports_reply_idx on public.reports (reply_id) where reply_id is not null;
create index wristband_replies_user_idx on public.wristband_replies (user_id, created_at);

-- ---------- text lengths -------------------------------------------------------------------
-- not valid: applies to new writes and leaves rows already stored alone.
alter table public.wristbands
  add constraint wristbands_note_length check (char_length(note) <= 2000) not valid;
alter table public.profiles
  add constraint profiles_city_length check (char_length(city) <= 120) not valid;
-- Room for the longest name, venue, city and date add_show() writes here.
alter table public.event_requests
  add constraint event_requests_query_length check (char_length(query) <= 500) not valid;

-- ---------- burst limits -------------------------------------------------------------------
-- Args: the column holding the author, the most rows allowed, the window.
-- The window trusts created_at, so clients must not be able to set it on these tables.
revoke insert on public.wristband_likes, public.follows, public.event_requests from anon, authenticated;
grant insert (user_id, wristband_id) on public.wristband_likes to authenticated;
grant insert (follower_id, followee_id) on public.follows to authenticated;
grant insert (user_id, query) on public.event_requests to authenticated;

-- shortcut: undoing and redoing isn't counted, add a log table if someone abuses that.
create or replace function public.limit_rows()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count int;
begin
  execute format('select count(*) from public.%I where %I = $1 and created_at > now() - $2',
                 tg_table_name, tg_argv[0])
    into v_count
    using (to_jsonb(new) ->> tg_argv[0])::uuid, tg_argv[2]::interval;
  if v_count >= tg_argv[1]::int then
    raise exception 'rate_limit' using errcode = '53400';
  end if;
  return new;
end;
$$;

revoke all on function public.limit_rows() from public, anon, authenticated;

create trigger wristband_replies_limit before insert on public.wristband_replies
  for each row execute function public.limit_rows('user_id', '30', '10 minutes');
create trigger follows_limit before insert on public.follows
  for each row execute function public.limit_rows('follower_id', '200', '1 hour');
create trigger wristband_likes_limit before insert on public.wristband_likes
  for each row execute function public.limit_rows('user_id', '500', '1 hour');
-- add_show() records each show here and enforces its own 50 a day; this only stops direct inserts.
create trigger event_requests_limit before insert on public.event_requests
  for each row execute function public.limit_rows('user_id', '100', '1 day');

-- ---------- counts for one page of the feed ------------------------------------------------
-- Security invoker: likes and replies from people in a block with the viewer aren't counted.
create or replace function public.wristband_social_counts(p_ids uuid[])
returns table (wristband_id uuid, like_count int, reply_count int, liked boolean)
language sql stable security invoker
set search_path = ''
as $$
  select i.id,
         (select count(*)::int from public.wristband_likes l where l.wristband_id = i.id),
         (select count(*)::int from public.wristband_replies r where r.wristband_id = i.id),
         exists (select 1 from public.wristband_likes l
                  where l.wristband_id = i.id and l.user_id = (select auth.uid()))
    from (select distinct u.id from unnest(p_ids[1:100]) as u(id)) i;
$$;

revoke all on function public.wristband_social_counts(uuid[]) from public, anon;
grant execute on function public.wristband_social_counts(uuid[]) to authenticated;

-- ---------- search -------------------------------------------------------------------------
-- Planned for one exact word, Postgres sometimes scans every event (about 2 s on 188,000 rows)
-- instead of using the trigram indexes (about 10 ms).
alter function public.search_events(text, int) set plan_cache_mode = force_generic_plan;
