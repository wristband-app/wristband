-- F3-01: aggregate score + histogram, countable across ALL wristbands.
-- SECURITY DEFINER because the wristbands SELECT policy filters to the viewer's
-- friends / their own rows / everyone-visibility rows. A viewer in Edmonton
-- would otherwise see an average biased to the subset they can read directly.
-- A simple view would inherit RLS; a materialized view would need a refresh
-- trigger on every wristbands insert/update/delete and would be stale between
-- refreshes. A function is always fresh and bypasses RLS only for the aggregate.
-- Pinned search_path (public, pg_temp) mirrors handle_new_user; prevents
-- search_path injection per Supabase security lint 0011.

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
  select
    coalesce(avg(w.score)::numeric(4,2), 0)                                  as avg,
    coalesce(count(*)::int, 0)                                               as count,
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
    ]                                                                        as buckets
  from public.wristbands w
  where w.event_id = p_event_id
$$;

revoke all on function public.event_score(uuid) from public;
grant  execute on function public.event_score(uuid) to authenticated;
