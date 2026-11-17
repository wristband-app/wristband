-- supabase/tests/rls_guard.sql
-- Every table in schema 'public' must have RLS enabled AND at least one
-- policy. Passes silently on zero tables.

do $$
declare
  rec record;
  violations text := '';
begin
  for rec in
    select
      c.relname                                  as table_name,
      c.relrowsecurity                           as rls_enabled,
      (
        select count(*)
        from pg_policies p
        where p.schemaname = 'public'
          and p.tablename  = c.relname
      )                                          as policy_count
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind = 'r'                        -- ordinary tables only
      and c.relname not like 'pg\_%'  escape '\'
      and c.relname not like '\_supabase%' escape '\'
  loop
    if not rec.rls_enabled then
      violations := violations
        || format(E'\n  - %I: RLS disabled', rec.table_name);
    elsif rec.policy_count = 0 then
      violations := violations
        || format(E'\n  - %I: RLS enabled but no policies', rec.table_name);
    end if;
  end loop;

  if length(violations) > 0 then
    raise exception using
      message = 'RLS guard failed. Every public table needs RLS enabled and '
             || 'at least one policy.',
      detail  = violations;
  end if;
end
$$ language plpgsql;

-- F1-03: verify the handle_new_user trigger ships with the migration.
-- Fails loudly if the migration 20261116040000_handle_new_user.sql was removed.
do $$
begin
  if not exists (
    select 1 from pg_trigger
    where tgname = 'on_auth_user_created'
      and tgrelid = 'auth.users'::regclass
  ) then
    raise exception
      'handle_new_user trigger missing on auth.users';
  end if;
end
$$ language plpgsql;

-- F2-01: verify the tsvector `search` column exists and that full-text
-- search returns at least one seeded row for a known probe term.
-- If the seed file is refactored, update the probe term here in lockstep.
do $$
declare
  hits int;
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name   = 'events'
       and column_name  = 'search'
  ) then
    raise exception 'events: tsvector `search` column missing (F2-01)';
  end if;

  select count(*) into hits
    from public.events
    where search @@ websearch_to_tsquery('english', 'Crimson');

  if hits < 1 then
    raise exception
      'events: full-text search returned 0 rows for probe term "Crimson" '
      'against the seed (F2-01). Either the generated column is wrong or '
      'the seed no longer contains the probe term.';
  end if;
end$$ language plpgsql;

-- F2-04: event_requests RLS probe.
-- Verifies: table + RLS enabled; exactly one insert policy with the correct
-- name; no select/update/delete policies; insert-as-self succeeds; cross-user
-- insert is blocked; authenticated select returns no rows.
--
-- Probe users are inserted into auth.users; the handle_new_user trigger (F1-03)
-- creates their profiles, exactly as a real sign-up does. No superuser-only
-- settings are needed.
do $$
declare
  v_user_a      uuid := gen_random_uuid();
  v_user_b      uuid := gen_random_uuid();
  v_policy_count int;
  v_row_count    int;
  v_blocked      bool;
begin
  -- 1. table exists and has RLS enabled.
  if not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'event_requests'
      and c.relrowsecurity
  ) then
    raise exception
      'event_requests: table missing or RLS disabled (F2-04)';
  end if;

  -- 2. exactly one insert policy named "event_requests insert self".
  select count(*) into v_policy_count
    from pg_policies
    where schemaname = 'public'
      and tablename  = 'event_requests'
      and cmd        = 'INSERT'
      and policyname = 'event_requests insert self';
  if v_policy_count <> 1 then
    raise exception
      'event_requests: insert policy "event_requests insert self" not found '
      '(count=%) (F2-04)',
      v_policy_count;
  end if;

  -- 3. no select, update, or delete policies.
  select count(*) into v_policy_count
    from pg_policies
    where schemaname = 'public'
      and tablename  = 'event_requests'
      and cmd in ('SELECT', 'UPDATE', 'DELETE');
  if v_policy_count <> 0 then
    raise exception
      'event_requests: unexpected select/update/delete policy count % '
      '(expected 0) (F2-04)',
      v_policy_count;
  end if;

  -- Seed two probe users; handle_new_user creates their profiles.
  insert into auth.users (id, aud, role, email)
    values (v_user_a, 'authenticated', 'authenticated', 'rls-probe-a@example.invalid'),
           (v_user_b, 'authenticated', 'authenticated', 'rls-probe-b@example.invalid');

  -- 4. authenticated insert where user_id = auth.uid() succeeds.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_user_a), true);

  insert into public.event_requests (user_id, query)
    values (v_user_a, 'rls probe self-insert');

  reset role;

  -- 5. authenticated insert where user_id ≠ auth.uid() is blocked by
  -- the WITH CHECK policy.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_user_a), true);

  v_blocked := false;
  begin
    insert into public.event_requests (user_id, query)
      values (v_user_b, 'rls probe cross-user');
  exception when insufficient_privilege then
    v_blocked := true;
  end;

  reset role;

  if not v_blocked then
    raise exception
      'event_requests: cross-user insert was not blocked by RLS (F2-04)';
  end if;

  -- 6. authenticated select returns no rows (no SELECT policy present).
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_user_a), true);

  select count(*) into v_row_count from public.event_requests;

  reset role;

  if v_row_count <> 0 then
    raise exception
      'event_requests: select as authenticated returned % row(s) '
      '(expected 0, no SELECT policy) (F2-04)',
      v_row_count;
  end if;

  -- Cleanup: delete probe data as superuser (bypasses RLS).
  delete from public.event_requests where user_id in (v_user_a, v_user_b);
  delete from public.profiles        where id       in (v_user_a, v_user_b);
  delete from auth.users             where id       in (v_user_a, v_user_b);

exception when others then
  reset role;
  delete from public.event_requests where user_id in (v_user_a, v_user_b);
  delete from public.profiles        where id       in (v_user_a, v_user_b);
  delete from auth.users             where id       in (v_user_a, v_user_b);
  raise;
end
$$ language plpgsql;
