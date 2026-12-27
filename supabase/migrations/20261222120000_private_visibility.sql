-- Private wristbands are visible only to the owner.
-- The existing select policy already hides any value other than everyone /
-- friends from other people, including followers. This migration adds the
-- CHECK value, keeps private scores out of the public event aggregate, and
-- stops follower notifications for a private log.

do $$
declare
  cname text;
begin
  select con.conname into cname
  from pg_constraint con
  where con.conrelid = 'public.wristbands'::regclass
    and con.contype = 'c'
    and pg_get_constraintdef(con.oid) ilike '%visibility%';
  if cname is null then
    raise exception 'wristbands visibility CHECK constraint not found';
  end if;
  execute format('alter table public.wristbands drop constraint %I', cname);
end
$$;

alter table public.wristbands
  add constraint wristbands_visibility_check
  check (visibility in ('friends', 'everyone', 'private'));

-- Private ratings must not move the public average or histogram.
create or replace function public.event_score(p_event_id uuid)
returns table (
  avg      numeric,
  count    int,
  buckets  int[]
)
language sql
security definer
set search_path = public, pg_temp
stable
as $$
  with agg as (
    select
      count(*)::int                       as n,
      avg(w.score)::numeric(4,2)          as mean,
      array[
        count(*) filter (where w.score = 0)::int,
        count(*) filter (where w.score = 1)::int,
        count(*) filter (where w.score = 2)::int,
        count(*) filter (where w.score = 3)::int,
        count(*) filter (where w.score = 4)::int,
        count(*) filter (where w.score = 5)::int,
        count(*) filter (where w.score = 6)::int,
        count(*) filter (where w.score = 7)::int,
        count(*) filter (where w.score = 8)::int,
        count(*) filter (where w.score = 9)::int,
        count(*) filter (where w.score = 10)::int
      ]                                   as hist
    from public.wristbands w
    where w.event_id = p_event_id
      and w.visibility <> 'private'
  )
  select
    case when n >= 3 then mean else 0 end::numeric(4,2),
    n,
    case when n >= 3 then hist else array_fill(0, array[11]) end
  from agg
$$;

revoke all on function public.event_score(uuid) from public;
grant  execute on function public.event_score(uuid) to authenticated;

-- A private log is not visible to followers, so it must not notify them.
create or replace function public.notify_on_wristband()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.visibility = 'private' then
    return null;
  end if;
  begin
    -- Recipients follow the logger (so the wristband is visible to them under
    -- friends or everyone) and already have a wristband for this event.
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
revoke execute on function public.notify_on_wristband() from anon, authenticated;
