-- Preserve today's existing counter. The conflict update checks the latest locked
-- row, so only one request can claim the final slot for this user and UTC day.
create or replace function public.take_search_budget(p_user_id uuid)
returns boolean
language sql
security invoker
set search_path = ''
as $$
  with claimed as (
    insert into public.event_import_runs as runs (run_key, ran_at, imported)
    values ('user:' || p_user_id::text || ':' ||
            to_char(now() at time zone 'UTC', 'YYYY-MM-DD'), now(), 1)
    on conflict (run_key) do update
      set imported = runs.imported + 1, ran_at = excluded.ran_at
      where runs.imported < 30
    returning 1
  )
  select exists (select from claimed);
$$;

revoke all on function public.take_search_budget(uuid) from public, anon, authenticated;
grant execute on function public.take_search_budget(uuid) to service_role;
