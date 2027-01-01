-- "Who were you with?" becomes an invite. Picking someone tells them, and they show as having gone
-- with you once they accept or collect the show themselves (accepted_at). Until now these rows were a
-- private note, so nobody is told about rows that already exist.
--
-- A private wristband invites nobody and a private wristband accepts nothing: either would tell the
-- other person about a log only its owner may see.

alter table public.wristband_companions add column accepted_at timestamptz;

-- Only the functions below may set accepted_at.
revoke insert on public.wristband_companions from authenticated;
grant insert (wristband_id, companion_id) on public.wristband_companions to authenticated;

-- ---------- the notification ---------------------------------------------------------------
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('follow', 'same_show', 'first_wristband', 'show_invite'));

-- Kept after the invite is withdrawn or declined, so adding someone again never pushes twice.
create unique index notifications_show_invite_once
  on public.notifications (user_id, wristband_id) where kind = 'show_invite';
-- For the hourly limit below.
create index notifications_show_invite_actor
  on public.notifications (actor_id, created_at) where kind = 'show_invite';

-- Already collected means already answered. Each invite can push to someone's phone, so an owner gets
-- 100 an hour across all their wristbands (limit_rows() needs the author on the row itself). Sent
-- notifications count too, so taking people off doesn't make room for more.
-- shortcut: deleting the wristband deletes its notifications, add a log table if someone abuses that.
create or replace function public.accept_if_collected()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner uuid;
begin
  select o.user_id into v_owner from public.wristbands o where o.id = new.wristband_id;
  if (select count(*) from (
        select c.wristband_id, c.companion_id from public.wristband_companions c
        join public.wristbands w on w.id = c.wristband_id
        where w.user_id = v_owner and c.created_at > now() - interval '1 hour'
        union
        select n.wristband_id, n.user_id from public.notifications n
        where n.actor_id = v_owner and n.kind = 'show_invite'
          and n.created_at > now() - interval '1 hour') sent) >= 100 then
    raise exception 'rate_limit' using errcode = '53400';
  end if;
  if exists (
    select 1 from public.wristbands mine
    join public.wristbands theirs on theirs.event_id = mine.event_id
    where mine.id = new.wristband_id and theirs.user_id = new.companion_id
      and theirs.visibility <> 'private') then
    new.accepted_at := now();
  end if;
  return new;
end;
$$;

create trigger wristband_companions_accept
  before insert on public.wristband_companions
  for each row execute function public.accept_if_collected();

-- Best effort, like the other notification triggers.
create or replace function public.notify_on_companion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  begin
    insert into public.notifications (user_id, actor_id, kind, wristband_id)
    select new.companion_id, w.user_id, 'show_invite', w.id
    from public.wristbands w
    where w.id = new.wristband_id and w.visibility <> 'private'
    on conflict (user_id, wristband_id) where kind = 'show_invite' do nothing;
  exception when others then
    raise warning 'notify_on_companion: %', sqlerrm;
  end;
  return null;
end;
$$;

create trigger wristband_companions_notify
  after insert on public.wristband_companions
  for each row execute function public.notify_on_companion();

-- Collecting the show answers every invite to it. A private wristband made visible sends the invites
-- it held back.
create or replace function public.accept_invites_on_wristband()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.visibility <> 'private' then
    update public.wristband_companions c set accepted_at = now()
    from public.wristbands w
    where w.id = c.wristband_id and w.event_id = new.event_id
      and c.companion_id = new.user_id and c.accepted_at is null;
    if tg_op = 'UPDATE' and old.visibility = 'private' then
      begin
        insert into public.notifications (user_id, actor_id, kind, wristband_id)
        select c.companion_id, new.user_id, 'show_invite', new.id
        from public.wristband_companions c where c.wristband_id = new.id
        on conflict (user_id, wristband_id) where kind = 'show_invite' do nothing;
      exception when others then
        raise warning 'accept_invites_on_wristband: %', sqlerrm;
      end;
    end if;
  end if;
  return null;
end;
$$;

create trigger wristbands_accept_invites
  after insert or update of visibility on public.wristbands
  for each row execute function public.accept_invites_on_wristband();

revoke all on function public.accept_if_collected(), public.notify_on_companion(),
  public.accept_invites_on_wristband() from public, anon, authenticated;

-- People already named who have the show too.
update public.wristband_companions c set accepted_at = now()
from public.wristbands w, public.wristbands theirs
where w.id = c.wristband_id and theirs.event_id = w.event_id
  and theirs.user_id = c.companion_id and theirs.visibility <> 'private';

-- ---------- reading and answering ----------------------------------------------------------
-- The caller's invites. DEFINER because the inviter's wristband may be friends-only and the caller
-- may not follow them; only the show and the caller's own answer come back.
create or replace function public.show_invites()
returns table (wristband_id uuid, event_id uuid, accepted boolean, collected boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select w.id, w.event_id, c.accepted_at is not null,
         exists (select 1 from public.wristbands mine
                 where mine.event_id = w.event_id and mine.user_id = c.companion_id)
  from public.wristband_companions c
  join public.wristbands w on w.id = c.wristband_id
  join public.notifications n
    on n.wristband_id = w.id and n.user_id = c.companion_id and n.kind = 'show_invite'
  where c.companion_id = (select auth.uid()) and w.visibility <> 'private'
    and not public.is_blocked_with(w.user_id);
$$;

-- Yes confirms it. No removes the caller from the inviter's wristband.
create or replace function public.answer_show_invite(p_wristband_id uuid, p_accept boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.show_invites() i where i.wristband_id = p_wristband_id) then
    raise exception 'answer_show_invite: no such invite' using errcode = 'P0002';
  end if;
  if p_accept then
    update public.wristband_companions c set accepted_at = coalesce(c.accepted_at, now())
    where c.wristband_id = p_wristband_id and c.companion_id = (select auth.uid());
  else
    delete from public.wristband_companions c
    where c.wristband_id = p_wristband_id and c.companion_id = (select auth.uid());
  end if;
end;
$$;

revoke all on function public.show_invites(), public.answer_show_invite(uuid, boolean) from public, anon;
grant execute on function public.show_invites(), public.answer_show_invite(uuid, boolean) to authenticated;

-- An invite shows while it stands, whoever follows whom.
alter policy "notifications select own" on public.notifications
  using (
    user_id = (select auth.uid())
    and not public.is_blocked_with(actor_id)
    and (kind <> 'follow' or exists (
          select 1 from public.follows f
          where f.follower_id = notifications.actor_id
            and f.followee_id = notifications.user_id))
    and case when kind = 'show_invite'
          then wristband_id in (select i.wristband_id from public.show_invites() i)
          else wristband_id is null or exists (
            select 1 from public.wristbands w where w.id = notifications.wristband_id)
        end
  );
