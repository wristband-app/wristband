-- Safety for user-generated content (App Store Review Guideline 1.2): block, report and a
-- server-side objectionable-content filter.
--
-- blocks: one row per (blocker, blocked). Blocking is mutual in effect: neither person can see
-- the other's profile, wristbands or notifications, follow the other, or be followed back.
-- Existing follows in both directions are removed when the block is created.
--
-- reports: write-only for clients. Moderators read them with the service role / SQL editor
-- (docs/launch/moderation.md). Rate-limited to keep the queue usable.
--
-- moderation.blocked_terms: words rejected in usernames, display names and wristband notes.
-- Lives outside `public`, so it is not reachable through the API.

-- ---------- blocks ----------------------------------------------------------------------

create table public.blocks (
  blocker_id uuid        not null references public.profiles(id) on delete cascade,
  blocked_id uuid        not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint blocks_no_self check (blocker_id <> blocked_id)
);

create index blocks_blocked_idx on public.blocks (blocked_id);

revoke update on public.blocks from anon, authenticated;
alter table public.blocks enable row level security;

-- Your own block list only. Who blocked *you* is never readable.
create policy "blocks select own"
  on public.blocks for select
  to authenticated
  using (blocker_id = (select auth.uid()));

create policy "blocks insert self"
  on public.blocks for insert
  to authenticated
  with check (blocker_id = (select auth.uid()));

create policy "blocks delete self"
  on public.blocks for delete
  to authenticated
  using (blocker_id = (select auth.uid()));

-- True when the caller and `other` are blocked in either direction. SECURITY DEFINER because the
-- "they blocked me" direction is not visible to the caller under the blocks RLS above.
-- Used inside the RLS policies below; stable so it is evaluated cheaply per row.
create or replace function public.is_blocked_with(other uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.blocks b
    where (b.blocker_id = (select auth.uid()) and b.blocked_id = other)
       or (b.blocker_id = other and b.blocked_id = (select auth.uid()))
  );
$$;

revoke all on function public.is_blocked_with(uuid) from public;
revoke execute on function public.is_blocked_with(uuid) from anon;
grant execute on function public.is_blocked_with(uuid) to authenticated;

-- Blocking removes follows both ways. DEFINER: the blocker can't delete the other person's
-- follow row under the follows RLS.
create or replace function public.unfollow_on_block()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.follows
  where (follower_id = new.blocker_id and followee_id = new.blocked_id)
     or (follower_id = new.blocked_id and followee_id = new.blocker_id);
  return null;
end;
$$;

revoke all on function public.unfollow_on_block() from public;
revoke execute on function public.unfollow_on_block() from anon, authenticated;

create trigger blocks_unfollow
  after insert on public.blocks
  for each row execute function public.unfollow_on_block();

-- The people you blocked, for Settings → Blocked accounts. DEFINER because their profiles are
-- hidden from you by the profiles policy below.
create or replace function public.my_blocked_accounts()
returns table (id uuid, username text, display_name text, avatar_url text, blocked_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username::text, p.display_name, p.avatar_url, b.created_at
  from public.blocks b
  join public.profiles p on p.id = b.blocked_id
  where b.blocker_id = (select auth.uid())
  order by b.created_at desc;
$$;

revoke all on function public.my_blocked_accounts() from public;
revoke execute on function public.my_blocked_accounts() from anon;
grant execute on function public.my_blocked_accounts() to authenticated;

-- ---------- hide blocked people everywhere ---------------------------------------------

-- Profiles: search, friend profile, follow lists. A taken-but-hidden username still fails the
-- unique index on save, which the username screen already handles as "taken".
alter policy "profiles select authenticated" on public.profiles
  using (not public.is_blocked_with(id));

-- Can't follow someone you blocked or who blocked you.
alter policy "follows insert self" on public.follows
  with check (follower_id = (select auth.uid()) and not public.is_blocked_with(followee_id));

-- Wristbands (Feed, Event detail "friends who went", friend profile).
alter policy "wristbands select visible" on public.wristbands
  using (
    not public.is_blocked_with(user_id)
    and (
      user_id = (select auth.uid())
      or visibility = 'everyone'
      or (
        visibility = 'friends'
        and exists (
          select 1 from public.follows f
          where f.follower_id = (select auth.uid())
            and f.followee_id = wristbands.user_id
        )
      )
    )
  );

-- Activity: nothing from someone in a block either way.
alter policy "notifications select own" on public.notifications
  using (
    user_id = (select auth.uid())
    and not public.is_blocked_with(actor_id)
    and (kind <> 'follow' or exists (
          select 1 from public.follows f
          where f.follower_id = notifications.actor_id
            and f.followee_id = notifications.user_id))
    and (wristband_id is null or exists (
          select 1 from public.wristbands w where w.id = notifications.wristband_id))
  );

-- ---------- reports ---------------------------------------------------------------------

create table public.reports (
  id               uuid        primary key default gen_random_uuid(),
  reporter_id      uuid        not null references public.profiles(id) on delete cascade,
  reported_user_id uuid        not null references public.profiles(id) on delete cascade,
  -- Set when the report is about one wristband (its note); kept as null if it's later removed.
  wristband_id     uuid                 references public.wristbands(id) on delete set null,
  reason           text        not null
    check (reason in ('spam', 'harassment', 'hate', 'sexual', 'violence', 'impersonation', 'other')),
  details          text        check (details is null or char_length(details) <= 1000),
  status           text        not null default 'open'
    check (status in ('open', 'actioned', 'dismissed')),
  reviewed_at      timestamptz,
  created_at       timestamptz not null default now(),
  constraint reports_no_self check (reporter_id <> reported_user_id)
);

create index reports_open_idx on public.reports (created_at desc) where status = 'open';
create index reports_reporter_idx on public.reports (reporter_id, created_at desc);

-- Clients may only insert, and only the report fields (never status / reviewed_at).
revoke all on public.reports from anon, authenticated;
grant insert (reporter_id, reported_user_id, wristband_id, reason, details)
  on public.reports to authenticated;

alter table public.reports enable row level security;

create policy "reports insert self"
  on public.reports for insert
  to authenticated
  with check (reporter_id = (select auth.uid()));

-- No SELECT / UPDATE / DELETE policies: moderators use the service role.

-- At most 20 reports per person per day, so one account can't flood the queue.
create or replace function public.limit_reports()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(*) from public.reports
      where reporter_id = new.reporter_id
        and created_at > now() - interval '1 day') >= 20 then
    raise exception 'report_limit' using errcode = '53400';
  end if;
  return new;
end;
$$;

revoke all on function public.limit_reports() from public;
revoke execute on function public.limit_reports() from anon, authenticated;

create trigger reports_limit
  before insert on public.reports
  for each row execute function public.limit_reports();

-- ---------- objectionable-content filter ------------------------------------------------

create schema if not exists moderation;
revoke all on schema moderation from public, anon, authenticated;

create table if not exists moderation.blocked_terms (
  term text primary key check (term = lower(term) and term ~ '^[a-z0-9]+$')
);

-- A starter list (whole words, matched case-insensitively after punctuation is stripped, so
-- "f.u.c.k" and "Fuck_you" both match). Extend it from the SQL editor:
--   insert into moderation.blocked_terms values ('word') on conflict do nothing;
insert into moderation.blocked_terms (term) values
  ('fuck'), ('fucker'), ('fucking'), ('motherfucker'), ('shit'), ('cunt'), ('bitch'),
  ('whore'), ('slut'), ('nigger'), ('nigga'), ('faggot'), ('fag'), ('retard'), ('kike'),
  ('spic'), ('chink'), ('tranny'), ('rapist'), ('nazi'), ('heil'), ('kkk')
on conflict do nothing;

-- True when `t` contains a blocked term as a whole word, or — with separators removed — is
-- exactly one (catches "f_u_c_k" in usernames without flagging "Scunthorpe").
create or replace function public.contains_blocked_term(t text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(t, '') <> '' and exists (
    select 1 from moderation.blocked_terms b
    where ' ' || regexp_replace(lower(t), '[^a-z0-9]+', ' ', 'g') || ' ' like '% ' || b.term || ' %'
       or regexp_replace(lower(t), '[^a-z0-9]+', '', 'g') = b.term
  );
$$;

revoke all on function public.contains_blocked_term(text) from public;
revoke execute on function public.contains_blocked_term(text) from anon, authenticated;

-- Rejects objectionable usernames / display names / notes with check_violation (23514) and the
-- message 'objectionable_content', which the app turns into a friendly error.
create or replace function public.reject_objectionable()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'profiles' then
    if public.contains_blocked_term(new.username::text) or public.contains_blocked_term(new.display_name) then
      raise exception 'objectionable_content' using errcode = '23514';
    end if;
  elsif tg_table_name = 'wristbands' then
    if public.contains_blocked_term(new.note) then
      raise exception 'objectionable_content' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.reject_objectionable() from public;
revoke execute on function public.reject_objectionable() from anon, authenticated;

create trigger profiles_reject_objectionable
  before insert or update of username, display_name on public.profiles
  for each row execute function public.reject_objectionable();

create trigger wristbands_reject_objectionable
  before insert or update of note on public.wristbands
  for each row execute function public.reject_objectionable();
