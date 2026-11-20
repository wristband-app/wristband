-- notifications: Activity (B15). Rows are written only by the trigger functions below.
-- Recipient = user_id; actor = the person who did the thing.
-- No payload column: display data (name, event, live score) is embedded at read time via
-- actor_id / wristband_id, so a score edit or name change shows up without a copy.
create table public.notifications (
  id           uuid        primary key default gen_random_uuid(),
  user_id      uuid        not null references public.profiles(id)   on delete cascade,
  actor_id     uuid        not null references public.profiles(id)   on delete cascade,
  kind         text        not null check (kind in ('follow', 'same_show', 'first_wristband')),
  -- Cascade: deleting a wristband removes the notifications that point at it.
  wristband_id uuid                 references public.wristbands(id) on delete cascade,
  read_at      timestamptz,
  created_at   timestamptz not null default now(),
  constraint notifications_no_self        check (user_id <> actor_id),
  constraint notifications_wristband_kind check ((kind = 'follow') = (wristband_id is null))
);

create index notifications_user_created_idx on public.notifications (user_id, created_at desc);
create index notifications_actor_idx        on public.notifications (actor_id);
create index notifications_wristband_idx    on public.notifications (wristband_id) where wristband_id is not null;

-- Dedupe, and the ON CONFLICT targets used by the trigger functions below.
create unique index notifications_follow_once    on public.notifications (user_id, actor_id)     where kind = 'follow';
create unique index notifications_first_once     on public.notifications (user_id, actor_id)     where kind = 'first_wristband';
create unique index notifications_same_show_once on public.notifications (user_id, wristband_id) where kind = 'same_show';

-- Clients read and mark read only. Inserts come from the SECURITY DEFINER triggers; deletes
-- come from FK cascades (which run as the table owner). The table-level UPDATE is revoked
-- first, then only read_at is granted back (same pattern as wristbands).
revoke all on public.notifications from anon;
revoke insert, update, delete, truncate on public.notifications from authenticated;
grant  update (read_at) on public.notifications to authenticated;

alter table public.notifications enable row level security;

-- Own rows only, and only while the thing they point at is still visible to you:
--  * follow rows while the follow still exists (unfollow hides; refollow re-shows, no duplicate);
--  * wristband rows while the wristbands RLS lets you read that wristband (the subquery runs
--    with the caller's RLS, so a friends-only wristband from someone you unfollowed is hidden).
create policy "notifications select own"
  on public.notifications for select
  to authenticated
  using (
    user_id = (select auth.uid())
    and (kind <> 'follow' or exists (
          select 1 from public.follows f
          where f.follower_id = notifications.actor_id
            and f.followee_id = notifications.user_id))
    and (wristband_id is null or exists (
          select 1 from public.wristbands w where w.id = notifications.wristband_id))
  );

-- Mark read. Column grants limit this to read_at; the policy limits it to own rows.
create policy "notifications update own"
  on public.notifications for update
  to authenticated
  using      (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- follows → "started following you". Best effort: the inner block swallows any error so a
-- notification bug can never block a follow. SECURITY DEFINER because clients have no INSERT
-- on notifications. search_path pinned. EXECUTE is revoked from public and, below, from anon and
-- authenticated by name (Supabase default privileges grant those directly), so it isn't RPC-callable.
create or replace function public.notify_on_follow()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    insert into public.notifications (user_id, actor_id, kind)
    values (new.followee_id, new.follower_id, 'follow')
    on conflict (user_id, actor_id) where kind = 'follow' do nothing;
  exception when others then
    raise warning 'notify_on_follow: %', sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function public.notify_on_follow() from public;

create trigger follows_notify
  after insert on public.follows
  for each row execute function public.notify_on_follow();

-- wristbands → "was at your show" + "logged their first wristband". Best effort, as above.
-- DEFINER because the logger can't read other users' friends-only wristbands for this event
-- and has no INSERT on notifications.
create or replace function public.notify_on_wristband()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    -- Recipients follow the logger (so the wristband is visible to them under any visibility)
    -- and already have a wristband for this event.
    insert into public.notifications (user_id, actor_id, kind, wristband_id)
    select w.user_id, new.user_id, 'same_show', new.id
    from public.wristbands w
    join public.follows f on f.follower_id = w.user_id and f.followee_id = new.user_id
    where w.event_id = new.event_id and w.user_id <> new.user_id
    on conflict (user_id, wristband_id) where kind = 'same_show' do nothing;

    -- First wristband: every follower, except those who just got same_show for this one.
    if not exists (select 1 from public.wristbands
                   where user_id = new.user_id and id <> new.id) then
      insert into public.notifications (user_id, actor_id, kind, wristband_id)
      select f.follower_id, new.user_id, 'first_wristband', new.id
      from public.follows f
      where f.followee_id = new.user_id
        and not exists (select 1 from public.notifications n
                        where n.user_id = f.follower_id and n.wristband_id = new.id)
      on conflict (user_id, actor_id) where kind = 'first_wristband' do nothing;
    end if;
  exception when others then
    raise warning 'notify_on_wristband: %', sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function public.notify_on_wristband() from public;

create trigger wristbands_notify
  after insert on public.wristbands
  for each row execute function public.notify_on_wristband();

-- Supabase default privileges grant EXECUTE to anon/authenticated by name; revoke from public
-- doesn't cover that.
revoke execute on function public.notify_on_follow(), public.notify_on_wristband() from anon, authenticated;
