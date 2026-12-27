-- Unrated logs store a NULL score. A rating, when present, stays 0 through 10.

alter table public.wristbands
  alter column score drop not null;

alter table public.wristbands
  drop constraint if exists wristbands_score_check;

alter table public.wristbands
  add constraint wristbands_score_check
  check (score is null or score between 0 and 10);

-- Public averages count only rated, non-private wristbands.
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
      and w.score is not null
  )
  select
    case when n >= 3 then mean else 0 end::numeric(4,2),
    n,
    case when n >= 3 then hist else array_fill(0, array[11]) end
  from agg
$$;

revoke all on function public.event_score(uuid) from public;
grant  execute on function public.event_score(uuid) to authenticated;
