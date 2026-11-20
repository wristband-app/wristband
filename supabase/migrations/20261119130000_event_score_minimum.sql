-- Privacy: hide an event's average and histogram until it has at least 3
-- ratings. With 1-2 ratings the average (and the histogram bars) reveal
-- individual users' scores, including friends-only wristbands. The count is
-- still returned so the app can say how many ratings exist.
--
-- Same signature, grants and SECURITY DEFINER as 20261118120000_event_score.sql;
-- only the body changes.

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
  )
  select
    case when n >= 3 then mean else 0 end::numeric(4,2),
    n,
    case when n >= 3 then hist else array_fill(0, array[11]) end
  from agg
$$;

revoke all on function public.event_score(uuid) from public;
grant  execute on function public.event_score(uuid) to authenticated;
