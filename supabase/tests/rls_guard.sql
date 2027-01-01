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

-- F3-01: event_score SECURITY DEFINER probe.
-- Seeds two users who do NOT follow each other, each with a wristband
-- (visibility='friends') for the same event. Calls event_score as user A
-- and asserts count=2 with the average and histogram hidden (fewer than 3
-- ratings). A third user then rates, and avg=(A+B+C)/3 confirms the function
-- bypasses the wristbands RLS visibility filter.
do $$
declare
  v_user_a   uuid    := gen_random_uuid();
  v_user_b   uuid    := gen_random_uuid();
  v_user_c   uuid    := gen_random_uuid();
  v_event_id uuid;
  v_score_a  int     := 7;
  v_score_b  int     := 9;
  v_score_c  int     := 9;  -- mean 8.33…: exercises round-to-2 vs numeric(4,2)
  v_buckets  int[];
  v_avg      numeric;
  v_count    int;
begin
  -- Seed probe users; handle_new_user creates their profiles.
  insert into auth.users (id, aud, role, email)
    values (v_user_a, 'authenticated', 'authenticated', 'rls-probe-f3-a@example.invalid'),
           (v_user_b, 'authenticated', 'authenticated', 'rls-probe-f3-b@example.invalid'),
           (v_user_c, 'authenticated', 'authenticated', 'rls-probe-f3-c@example.invalid');

  -- Insert a probe event (cleaned up at end).
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F3-01', 'Probe Venue', '2026-01-01 00:00:00+00',
            'rls-probe', 'probe-event-f3-01')
  returning id into v_event_id;

  -- Insert wristbands as superuser (bypasses RLS; trigger sets serial automatically).
  insert into public.wristbands (user_id, event_id, score, note, visibility)
    values (v_user_a, v_event_id, v_score_a, 'probe note A', 'friends'),
           (v_user_b, v_event_id, v_score_b, 'probe note B', 'friends');

  -- Call event_score as user A (no follow to B → plain RLS SELECT would hide
  -- user B's wristband, but the SECURITY DEFINER function must see both).
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_user_a), true);

  select es.avg, es.count, es.buckets into v_avg, v_count, v_buckets
    from public.event_score(v_event_id) es;

  reset role;

  -- Assert the function sees both wristbands regardless of RLS visibility.
  if v_count <> 2 then
    raise exception
      'event_score: expected count=2, got % — SECURITY DEFINER may not be bypassing RLS (F3-01)',
      v_count;
  end if;

  -- Fewer than 3 ratings: average and histogram must not leak individual scores.
  if v_avg <> 0 or v_buckets <> array_fill(0, array[11]) then
    raise exception
      'event_score: with 2 ratings expected avg=0 and empty histogram, got avg=% buckets=%',
      v_avg, v_buckets;
  end if;

  insert into public.wristbands (user_id, event_id, score, note, visibility)
    values (v_user_c, v_event_id, v_score_c, 'probe note C', 'friends');

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_user_a), true);

  select es.avg, es.count into v_avg, v_count
    from public.event_score(v_event_id) es;

  reset role;

  if v_count <> 3 or v_avg <> round((v_score_a + v_score_b + v_score_c)::numeric / 3, 2) then
    raise exception
      'event_score: with 3 ratings expected count=3 avg=%, got count=% avg=% (F3-01)',
      round((v_score_a + v_score_b + v_score_c)::numeric / 3, 2), v_count, v_avg;
  end if;

  -- Cleanup in normal path.
  -- Deleting auth.users cascades to profiles → wristbands; event can then be deleted.
  delete from public.wristbands where user_id in (v_user_a, v_user_b, v_user_c);
  delete from public.profiles   where id      in (v_user_a, v_user_b, v_user_c);
  delete from auth.users        where id      in (v_user_a, v_user_b, v_user_c);
  delete from public.events     where id = v_event_id;

exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_user_a, v_user_b, v_user_c);
  delete from public.profiles   where id      in (v_user_a, v_user_b, v_user_c);
  delete from auth.users        where id      in (v_user_a, v_user_b, v_user_c);
  delete from public.events     where id = v_event_id;
  raise;
end
$$ language plpgsql;

-- search_events: partial words, typos and city match, best match first.
-- Probe terms come from supabase/seed.sql ("Crimson Echo", "Crimson Circuit",
-- Chicago venues); update them in lockstep if the seed changes.
do $$
declare
  first_name text;
  hits int;
begin
  select name into first_name from public.search_events('crim') limit 1;
  if first_name is null or first_name not ilike 'crimson%' then
    raise exception 'search_events: prefix "crim" should rank a Crimson show first, got %', first_name;
  end if;

  select count(*) into hits from public.search_events('crimsn') where name ilike 'crimson%';
  if hits < 1 then
    raise exception 'search_events: typo "crimsn" found no Crimson shows';
  end if;

  select count(*) into hits from public.search_events('chicago') where venue_city = 'Chicago';
  if hits < 1 then
    raise exception 'search_events: city "chicago" found no Chicago shows';
  end if;

  select count(*) into hits from public.search_events('   ');
  if hits <> 0 then
    raise exception 'search_events: blank query should return 0 rows, got %', hits;
  end if;

  select count(*) into hits from public.search_events('%');
  if hits <> 0 then
    raise exception 'search_events: "%%" should match literally (0 rows), got %', hits;
  end if;
end$$ language plpgsql;

-- search_events as a signed-out caller: proves the anon grant and events RLS
-- (the probes above run as postgres, which skips both).
do $$
begin
  set local role anon;
  if not exists (select 1 from public.search_events('crim')) then
    raise exception 'search_events: anon cannot search events';
  end if;
end$$ language plpgsql;

-- F7-01: follows RLS probe. Select all authenticated, insert/delete self only,
-- no self-follow. Probe users get profiles via handle_new_user, as in a real sign-up.
do $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_c uuid := gen_random_uuid();
  v_count   int;
  v_blocked bool;
begin
  -- 0. one policy each, by name.
  select count(*) into v_count from pg_policies
    where schemaname = 'public' and tablename = 'follows'
      and (   (cmd = 'SELECT' and policyname = 'follows select authenticated')
           or (cmd = 'INSERT' and policyname = 'follows insert self')
           or (cmd = 'DELETE' and policyname = 'follows delete self'));
  if v_count <> 3 then
    raise exception 'follows: expected 3 named policies, found % (F7-01)', v_count;
  end if;

  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-f7-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-f7-b@example.invalid'),
           (v_c, 'authenticated', 'authenticated', 'rls-probe-f7-c@example.invalid');

  -- 1. as a: insert (a -> b) succeeds.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  insert into public.follows (follower_id, followee_id) values (v_a, v_b);

  -- 2. as a: insert (b -> c) is blocked.
  v_blocked := false;
  begin
    insert into public.follows (follower_id, followee_id) values (v_b, v_c);
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    reset role;
    raise exception 'follows: cross-user insert was not blocked (F7-01)';
  end if;

  -- 5. as a: self-follow rejected by follows_no_self.
  v_blocked := false;
  begin
    insert into public.follows (follower_id, followee_id) values (v_a, v_a);
  exception when check_violation then
    v_blocked := true;
  end;
  if not v_blocked then
    reset role;
    raise exception 'follows: self-follow was not rejected (F7-01)';
  end if;
  reset role;

  -- 3. as c (unrelated): can select the row.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_c), true);
  select count(*) into v_count from public.follows
    where follower_id = v_a and followee_id = v_b;
  reset role;
  if v_count <> 1 then
    raise exception 'follows: unrelated user saw % rows (expected 1) (F7-01)', v_count;
  end if;

  -- 4. as b (non-owner): delete removes 0 rows; row still there.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_b), true);
  delete from public.follows where follower_id = v_a and followee_id = v_b;
  get diagnostics v_count = row_count;
  reset role;
  if v_count <> 0 then
    raise exception 'follows: non-owner delete removed % rows (F7-01)', v_count;
  end if;
  select count(*) into v_count from public.follows
    where follower_id = v_a and followee_id = v_b;
  if v_count <> 1 then
    raise exception 'follows: row missing after non-owner delete (F7-01)';
  end if;

  -- 6. as a (owner): delete removes 1 row.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  delete from public.follows where follower_id = v_a and followee_id = v_b;
  get diagnostics v_count = row_count;
  reset role;
  if v_count <> 1 then
    raise exception 'follows: owner delete removed % rows (expected 1) (F7-01)', v_count;
  end if;

  delete from public.follows  where follower_id in (v_a, v_b, v_c);
  delete from public.profiles where id          in (v_a, v_b, v_c);
  delete from auth.users      where id          in (v_a, v_b, v_c);

exception when others then
  reset role;
  delete from public.follows  where follower_id in (v_a, v_b, v_c);
  delete from public.profiles where id          in (v_a, v_b, v_c);
  delete from auth.users      where id          in (v_a, v_b, v_c);
  raise;
end
$$ language plpgsql;

-- F7-02: wristbands visibility probe (the feed relies on the "wristbands select visible"
-- policy). A follows B; nobody follows C. B and C each have a friends and an everyone row.
do $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_c uuid := gen_random_uuid();
  v_event_1 uuid;
  v_event_2 uuid;
  v_count int;
  v_text  text;
begin
  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-f7-feed-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-f7-feed-b@example.invalid'),
           (v_c, 'authenticated', 'authenticated', 'rls-probe-f7-feed-c@example.invalid');

  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F7-02 one', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-f7-02-1')
  returning id into v_event_1;
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F7-02 two', 'Probe Venue', '2026-01-02 00:00:00+00', 'rls-probe', 'probe-event-f7-02-2')
  returning id into v_event_2;

  insert into public.follows (follower_id, followee_id) values (v_a, v_b);

  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_b, v_event_1, 8, 'friends'),
           (v_b, v_event_2, 8, 'everyone'),
           (v_c, v_event_1, 8, 'friends'),
           (v_c, v_event_2, 8, 'everyone');

  -- as a: both of b's rows, only c's everyone row.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  select count(*) into v_count from public.wristbands
    where user_id = v_b and event_id in (v_event_1, v_event_2);
  if v_count <> 2 then
    reset role;
    raise exception 'wristbands: follower saw % of the followee''s rows (expected 2) (F7-02)', v_count;
  end if;
  select string_agg(visibility, ',') into v_text from public.wristbands
    where user_id = v_c and event_id in (v_event_1, v_event_2);
  if v_text is distinct from 'everyone' then
    reset role;
    raise exception 'wristbands: non-followee rows visible as % (expected only everyone) (F7-02)', v_text;
  end if;

  -- The community feed must not collapse two people's logs of the same show.
  select count(*) into v_count from public.wristbands w
    join public.profiles p on p.id = w.user_id
    where w.user_id <> v_a and w.event_id = v_event_2;
  if v_count <> 2 then
    reset role;
    raise exception 'community feed lost distinct logs of one show (DF-5)';
  end if;

  -- as c: b's friends row stays hidden.
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_c), true);
  -- C follows nobody. The public log must still appear with its author.
  select count(*) into v_count from public.wristbands w
    join public.profiles p on p.id = w.user_id
    where w.user_id <> v_c and w.event_id = v_event_2;
  if v_count <> 1 then
    reset role;
    raise exception 'viewer without follows cannot see a public post (DF-5)';
  end if;
  select count(*) into v_count from public.wristbands
    where user_id = v_b and visibility = 'friends' and event_id in (v_event_1, v_event_2);
  reset role;
  if v_count <> 0 then
    raise exception 'wristbands: a non-follower saw a friends row (F7-02)';
  end if;

  delete from public.wristbands where event_id in (v_event_1, v_event_2);
  delete from public.follows    where follower_id = v_a;
  delete from public.events     where id in (v_event_1, v_event_2);
  delete from public.profiles   where id in (v_a, v_b, v_c);
  delete from auth.users        where id in (v_a, v_b, v_c);

exception when others then
  reset role;
  delete from public.wristbands where event_id in (v_event_1, v_event_2);
  delete from public.follows    where follower_id = v_a;
  delete from public.events     where id in (v_event_1, v_event_2);
  delete from public.profiles   where id in (v_a, v_b, v_c);
  delete from auth.users        where id in (v_a, v_b, v_c);
  raise;
end
$$ language plpgsql;

-- F7-04: notifications probe. Triggers on follows and wristbands write the rows; clients
-- can only read and mark read. A follows B; B and D both have wristbands for event E.
-- Users: a = actor, b = follows a and shares E, c = follows a (no wristband), d = shares E, no follow.
do $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_c uuid := gen_random_uuid();
  v_d uuid := gen_random_uuid();
  v_event   uuid;
  v_wb_a    uuid;
  v_count   int;
  v_blocked bool;
begin
  -- 0. exactly two policies, by name and command; none for INSERT or DELETE.
  select count(*) into v_count from pg_policies
    where schemaname = 'public' and tablename = 'notifications';
  if v_count <> 2 then
    raise exception 'notifications: expected 2 policies, found % (F7-04)', v_count;
  end if;
  select count(*) into v_count from pg_policies
    where schemaname = 'public' and tablename = 'notifications'
      and (   (cmd = 'SELECT' and policyname = 'notifications select own')
           or (cmd = 'UPDATE' and policyname = 'notifications update own'));
  if v_count <> 2 then
    raise exception 'notifications: policies are not the 2 named ones (F7-04)';
  end if;

  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-f7-act-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-f7-act-b@example.invalid'),
           (v_c, 'authenticated', 'authenticated', 'rls-probe-f7-act-c@example.invalid'),
           (v_d, 'authenticated', 'authenticated', 'rls-probe-f7-act-d@example.invalid');

  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F7-04', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-f7-04')
  returning id into v_event;

  -- 2. as a: follow b. The trigger fires under a client role and writes b's row.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  insert into public.follows (follower_id, followee_id) values (v_a, v_b);
  reset role;
  select count(*) into v_count from public.notifications
    where kind = 'follow' and user_id = v_b and actor_id = v_a;
  if v_count <> 1 then
    raise exception 'notifications: follow created % rows for the followee (expected 1) (F7-04)', v_count;
  end if;

  -- 3. unfollow and follow again: still one row.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  delete from public.follows where follower_id = v_a and followee_id = v_b;
  reset role;

  -- while the follow doesn't exist, b can't see the follow row (the policy hides it).
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_b), true);
  select count(*) into v_count from public.notifications where kind = 'follow';
  reset role;
  if v_count <> 0 then
    raise exception 'notifications: follow row visible to b after unfollow (% rows) (F7-04)', v_count;
  end if;

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  insert into public.follows (follower_id, followee_id) values (v_a, v_b);
  reset role;
  select count(*) into v_count from public.notifications
    where kind = 'follow' and user_id = v_b and actor_id = v_a;
  if v_count <> 1 then
    raise exception 'notifications: refollow left % rows (expected 1) (F7-04)', v_count;
  end if;

  -- 4. as b: sees own row. As c: sees none of b's.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_b), true);
  select count(*) into v_count from public.notifications;
  reset role;
  if v_count <> 1 then
    raise exception 'notifications: recipient saw % rows (expected 1) (F7-04)', v_count;
  end if;

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_c), true);
  select count(*) into v_count from public.notifications where user_id = v_b;
  reset role;
  if v_count <> 0 then
    raise exception 'notifications: unrelated user saw % of another user''s rows (F7-04)', v_count;
  end if;

  -- 5. as c: direct inserts are refused (no INSERT privilege), for self and for b.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_c), true);
  v_blocked := false;
  begin
    insert into public.notifications (user_id, actor_id, kind) values (v_c, v_a, 'follow');
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    reset role;
    raise exception 'notifications: client insert for self was not blocked (F7-04)';
  end if;
  v_blocked := false;
  begin
    insert into public.notifications (user_id, actor_id, kind) values (v_b, v_a, 'follow');
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    reset role;
    raise exception 'notifications: client insert for another user was not blocked (F7-04)';
  end if;

  -- 6. as c: update of b's row touches 0 rows.
  update public.notifications set read_at = now() where user_id = v_b;
  get diagnostics v_count = row_count;
  reset role;
  if v_count <> 0 then
    raise exception 'notifications: non-owner update touched % rows (F7-04)', v_count;
  end if;

  -- as b: read_at update touches 1 row; any other column is refused.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_b), true);
  update public.notifications set read_at = now() where user_id = v_b;
  get diagnostics v_count = row_count;
  if v_count <> 1 then
    reset role;
    raise exception 'notifications: owner read_at update touched % rows (expected 1) (F7-04)', v_count;
  end if;
  v_blocked := false;
  begin
    update public.notifications set actor_id = v_c where user_id = v_b;
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  reset role;
  if not v_blocked then
    raise exception 'notifications: updating actor_id was not blocked (F7-04)';
  end if;

  -- 7. b and c follow a. b and d log event E first (as postgres, bypassing RLS; triggers still fire).
  insert into public.follows (follower_id, followee_id) values (v_b, v_a), (v_c, v_a);
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_b, v_event, 8, 'friends'),
           (v_d, v_event, 8, 'friends');

  -- a logs E (friends-only) as a client.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_a, v_event, 10, 'friends')
  returning id into v_wb_a;
  reset role;

  select count(*) into v_count from public.notifications
    where kind = 'same_show' and user_id = v_b and actor_id = v_a and wristband_id = v_wb_a;
  if v_count <> 1 then
    raise exception 'notifications: same_show for a follower who shares the show: % rows (expected 1) (F7-04)', v_count;
  end if;
  select count(*) into v_count from public.notifications where user_id = v_d and actor_id = v_a;
  if v_count <> 0 then
    raise exception 'notifications: non-follower d got % rows from a (expected 0) (F7-04)', v_count;
  end if;
  select count(*) into v_count from public.notifications
    where kind = 'first_wristband' and user_id = v_c and actor_id = v_a and wristband_id = v_wb_a;
  if v_count <> 1 then
    raise exception 'notifications: first_wristband for follower c: % rows (expected 1) (F7-04)', v_count;
  end if;
  select count(*) into v_count from public.notifications
    where kind = 'first_wristband' and user_id = v_b and actor_id = v_a;
  if v_count <> 0 then
    raise exception 'notifications: b got first_wristband as well as same_show (F7-04)';
  end if;
  select count(*) into v_count from public.notifications where user_id = v_a and actor_id = v_a;
  if v_count <> 0 then
    raise exception 'notifications: a notified themselves (F7-04)';
  end if;

  -- 8. c unfollows a: a's friends-only wristband is hidden from c, so is the notification.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_c), true);
  delete from public.follows where follower_id = v_c and followee_id = v_a;
  select count(*) into v_count from public.notifications
    where kind = 'first_wristband' and actor_id = v_a;
  reset role;
  if v_count <> 0 then
    raise exception 'notifications: c still sees % first_wristband row(s) after unfollowing (F7-04)', v_count;
  end if;
  -- hidden, not deleted: the row is still there as postgres.
  select count(*) into v_count from public.notifications
    where kind = 'first_wristband' and user_id = v_c and actor_id = v_a;
  if v_count <> 1 then
    raise exception 'notifications: unfollow left % first_wristband row(s) for c (expected 1) (F7-04)', v_count;
  end if;

  -- 9. a deletes the wristband: its notifications cascade away.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  delete from public.wristbands where id = v_wb_a;
  reset role;
  select count(*) into v_count from public.notifications where wristband_id = v_wb_a;
  if v_count <> 0 then
    raise exception 'notifications: % row(s) survived the wristband delete (F7-04)', v_count;
  end if;

  -- 10. cleanup.
  delete from public.notifications where user_id in (v_a, v_b, v_c, v_d);
  delete from public.wristbands    where event_id = v_event;
  delete from public.follows       where follower_id in (v_a, v_b, v_c, v_d);
  delete from public.events        where id = v_event;
  delete from public.profiles      where id in (v_a, v_b, v_c, v_d);
  delete from auth.users           where id in (v_a, v_b, v_c, v_d);

exception when others then
  reset role;
  delete from public.notifications where user_id in (v_a, v_b, v_c, v_d);
  delete from public.wristbands    where event_id = v_event;
  delete from public.follows       where follower_id in (v_a, v_b, v_c, v_d);
  delete from public.events        where id = v_event;
  delete from public.profiles      where id in (v_a, v_b, v_c, v_d);
  delete from auth.users           where id in (v_a, v_b, v_c, v_d);
  raise;
end
$$ language plpgsql;

-- F10-05: delete_my_account probe. A, B and C are seeded across every user-owned table (the
-- triggers add the notifications). A deletes themself: nothing of A may remain, nothing that
-- doesn't involve A may change, events survive, and a repeat call is a no-op. Also guards the
-- catalog: every public FK to auth.users / profiles must be ON DELETE CASCADE, so a future
-- table that forgets it fails here instead of blocking account deletion.
-- Rows are counted as postgres (RLS skipped). The snapshot is a text of per-table counts of
-- rows that don't involve a_id: profiles, wristbands, saved_events, event_requests, follows,
-- notifications.
create or replace function pg_temp.f10_snapshot(a_id uuid, a_wristbands uuid[])
returns text
language sql
as $$
  select concat_ws('/',
    (select count(*) from public.profiles       where id <> a_id),
    (select count(*) from public.wristbands     where user_id <> a_id),
    (select count(*) from public.saved_events   where user_id <> a_id),
    (select count(*) from public.event_requests where user_id <> a_id),
    (select count(*) from public.follows        where follower_id <> a_id and followee_id <> a_id),
    (select count(*) from public.notifications
       where user_id <> a_id and actor_id <> a_id
         and (wristband_id is null or not (wristband_id = any (a_wristbands)))));
$$;

do $$
declare
  v_a  uuid := gen_random_uuid();
  v_b  uuid := gen_random_uuid();
  v_c  uuid := gen_random_uuid();
  v_e1 uuid;
  v_e2 uuid;
  v_wb_a    uuid[];
  v_before  text;
  v_after   text;
  v_count   int;
  v_blocked bool;
  v_message text;
  v_offenders text;
begin
  -- 0. catalog: shape, grants and the cascade guard.
  select count(*) into v_count from pg_proc
    where oid = 'public.delete_my_account()'::regprocedure and pronargs = 0 and prosecdef;
  if v_count <> 1 then
    raise exception 'delete_my_account: must take no arguments and be SECURITY DEFINER (F10-05)';
  end if;
  if has_function_privilege('anon', 'public.delete_my_account()', 'execute') then
    raise exception 'delete_my_account: anon can execute it (F10-05)';
  end if;
  if not has_function_privilege('authenticated', 'public.delete_my_account()', 'execute') then
    raise exception 'delete_my_account: authenticated cannot execute it (F10-05)';
  end if;
  select string_agg(c.conrelid::regclass::text || '.' || c.conname, ', ') into v_offenders
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    where c.contype = 'f'
      and t.relnamespace = 'public'::regnamespace
      and c.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass)
      and c.confdeltype <> 'c';
  if v_offenders is not null then
    raise exception 'delete_my_account: FK to auth.users/profiles is not ON DELETE CASCADE: % (F10-05)', v_offenders;
  end if;

  -- 1. seed as postgres. B logs E1 first, then the follows, then A logs E1, so the triggers write
  -- follow rows (A as actor and as recipient), same_show (b, A's wristband) and first_wristband (c).
  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-f10-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-f10-b@example.invalid'),
           (v_c, 'authenticated', 'authenticated', 'rls-probe-f10-c@example.invalid');

  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F10-05 one', 'Probe Venue', '2026-01-01 00:00:00+00', 'probe-f10', 'probe-event-f10-1')
  returning id into v_e1;
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe F10-05 two', 'Probe Venue', '2026-01-02 00:00:00+00', 'probe-f10', 'probe-event-f10-2')
  returning id into v_e2;

  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_b, v_e1, 8, 'friends'),
           (v_c, v_e2, 7, 'friends');
  insert into public.follows (follower_id, followee_id)
    values (v_a, v_b), (v_b, v_a), (v_c, v_a), (v_b, v_c);
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_a, v_e1, 10, 'friends');
  insert into public.saved_events (user_id, event_id) values (v_a, v_e2), (v_b, v_e2);
  insert into public.event_requests (user_id, query) values (v_a, 'probe f10 a'), (v_b, 'probe f10 b');

  select array_agg(id) into v_wb_a from public.wristbands where user_id = v_a;

  -- 2. snapshot, and prove the seed isn't vacuous: A is involved in every table.
  if (select count(*) from public.wristbands where user_id = v_a) = 0
     or (select count(*) from public.saved_events where user_id = v_a) = 0
     or (select count(*) from public.event_requests where user_id = v_a) = 0
     or (select count(*) from public.follows where follower_id = v_a) = 0
     or (select count(*) from public.follows where followee_id = v_a) = 0
     or (select count(*) from public.notifications where user_id = v_a) = 0
     or (select count(*) from public.notifications where actor_id = v_a) = 0
     or (select count(*) from public.notifications where wristband_id = any (v_wb_a)) = 0 then
    raise exception 'delete_my_account: seed did not create rows for every table involving a (F10-05)';
  end if;
  v_before := pg_temp.f10_snapshot(v_a, v_wb_a);
  select count(*) into v_count from public.notifications
    where user_id <> v_a and actor_id <> v_a;
  if v_count = 0 then
    raise exception 'delete_my_account: seed has no notifications that exclude a (F10-05)';
  end if;

  -- 3. anon can't call it.
  set local role anon;
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  v_blocked := false;
  begin
    perform public.delete_my_account();
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  reset role;
  if not v_blocked then
    raise exception 'delete_my_account: anon call was not blocked (F10-05)';
  end if;

  -- 4. authenticated without a sub claim: our own 42501.
  set local role authenticated;
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  v_blocked := false;
  begin
    perform public.delete_my_account();
  exception when insufficient_privilege then
    v_blocked := true;
    v_message := sqlerrm;
  end;
  reset role;
  if not v_blocked or v_message not like '%not signed in%' then
    raise exception 'delete_my_account: call without a sub was not refused by the function (F10-05)';
  end if;
  if pg_temp.f10_snapshot(v_a, v_wb_a) <> v_before
     or not exists (select 1 from auth.users where id = v_a) then
    raise exception 'delete_my_account: a refused call changed data (F10-05)';
  end if;

  -- 5. as a: delete themself.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  perform public.delete_my_account();
  reset role;

  -- 6. nothing of a remains; everyone else is untouched; events survive.
  if exists (select 1 from auth.users where id = v_a)
     or exists (select 1 from public.profiles where id = v_a)
     or exists (select 1 from public.wristbands where user_id = v_a or id = any (v_wb_a))
     or exists (select 1 from public.saved_events where user_id = v_a)
     or exists (select 1 from public.event_requests where user_id = v_a)
     or exists (select 1 from public.follows where follower_id = v_a or followee_id = v_a)
     or exists (select 1 from public.notifications
                where user_id = v_a or actor_id = v_a or wristband_id = any (v_wb_a)) then
    raise exception 'delete_my_account: rows of a survived the delete (F10-05)';
  end if;
  v_after := pg_temp.f10_snapshot(v_a, v_wb_a);
  if v_after <> v_before then
    raise exception 'delete_my_account: others'' rows changed: before % after % (F10-05)', v_before, v_after;
  end if;
  select count(*) into v_count from auth.users where id in (v_b, v_c);
  if v_count <> 2 then
    raise exception 'delete_my_account: b or c vanished from auth.users (F10-05)';
  end if;
  select count(*) into v_count from public.profiles where id in (v_b, v_c);
  if v_count <> 2 then
    raise exception 'delete_my_account: b or c vanished from profiles (F10-05)';
  end if;
  select count(*) into v_count from public.events where id in (v_e1, v_e2);
  if v_count <> 2 then
    raise exception 'delete_my_account: events did not survive (F10-05)';
  end if;

  -- 7. repeat call with the same (now stale) token: no-op, no error.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_a), true);
  perform public.delete_my_account();
  reset role;
  if pg_temp.f10_snapshot(v_a, v_wb_a) <> v_before then
    raise exception 'delete_my_account: repeat call changed data (F10-05)';
  end if;

  -- 8. cleanup.
  delete from public.notifications  where user_id in (v_a, v_b, v_c);
  delete from public.wristbands     where event_id in (v_e1, v_e2);
  delete from public.saved_events   where user_id in (v_a, v_b, v_c);
  delete from public.event_requests where user_id in (v_a, v_b, v_c);
  delete from public.follows        where follower_id in (v_a, v_b, v_c);
  delete from public.events         where id in (v_e1, v_e2);
  delete from public.profiles       where id in (v_a, v_b, v_c);
  delete from auth.users            where id in (v_a, v_b, v_c);

exception when others then
  reset role;
  delete from public.notifications  where user_id in (v_a, v_b, v_c);
  delete from public.wristbands     where event_id in (v_e1, v_e2);
  delete from public.saved_events   where user_id in (v_a, v_b, v_c);
  delete from public.event_requests where user_id in (v_a, v_b, v_c);
  delete from public.follows        where follower_id in (v_a, v_b, v_c);
  delete from public.events         where id in (v_e1, v_e2);
  delete from public.profiles       where id in (v_a, v_b, v_c);
  delete from auth.users            where id in (v_a, v_b, v_c);
  raise;
end
$$ language plpgsql;

-- F9-02: avatars bucket, storage.objects policies and the two profiles constraints.
-- Unlike the other probes this one has NO cleanup deletes: Supabase's delete guard may reject
-- DELETE on storage.objects. Everything runs in an inner block that ends by raising a sentinel
-- (sqlstate WBPRB) and catches only that, so the subtransaction rollback undoes every insert
-- (auth users, profiles, objects) and the set local role / claims. Any other error propagates
-- and fails CI.
do $$
declare
  v_a uuid := 'a9020000-0000-4000-8000-00000000000a';
  v_b uuid := 'b9020000-0000-4000-8000-00000000000b';
  v_count   int;
  v_blocked bool;
  v_text    text;
  v_text2   text;
  v_bad     text;
begin
  begin
    -- 0. catalog.
    if to_regclass('storage.objects') is null or to_regclass('storage.buckets') is null then
      raise exception 'storage schema missing in the CI database; add [storage] enabled = true to config.toml (F9-02)';
    end if;
    select count(*) into v_count from storage.buckets
      where id = 'avatars' and public and file_size_limit = 1048576
        and allowed_mime_types = array['image/jpeg'];
    if v_count <> 1 then
      raise exception 'avatars bucket must be public, 1048576 bytes, image/jpeg only (F9-02)';
    end if;
    select string_agg(policyname || ':' || cmd, ',' order by policyname) into v_text
      from pg_policies
      where schemaname = 'storage' and tablename = 'objects' and policyname like 'avatars %';
    if v_text is distinct from
       'avatars delete own:DELETE,avatars insert own:INSERT,avatars select own:SELECT,avatars update own:UPDATE' then
      raise exception 'avatars policies are not the 4 named ones: % (F9-02)', v_text;
    end if;
    -- Delete can't be behavior-tested (delete guard), so pin it to the tested update rule.
    select qual into v_text from pg_policies
      where schemaname = 'storage' and tablename = 'objects' and policyname = 'avatars delete own';
    select qual into v_text2 from pg_policies
      where schemaname = 'storage' and tablename = 'objects' and policyname = 'avatars update own';
    if v_text is null or v_text is distinct from v_text2 then
      raise exception 'avatars delete policy qual differs from the update policy qual (F9-02)';
    end if;
    select count(*) into v_count from pg_constraint
      where conrelid = 'public.profiles'::regclass and contype = 'c'
        and conname in ('profiles_avatar_url_own_object', 'profiles_display_name_shape');
    if v_count <> 2 then
      raise exception 'profiles avatar_url / display_name check constraints missing (F9-02)';
    end if;
    select string_agg(conname, ', ') into v_bad from pg_constraint
      where conrelid = 'storage.objects'::regclass and contype = 'f'
        and confrelid = 'auth.users'::regclass and confdeltype not in ('c', 'n');
    if v_bad is not null then
      raise exception 'storage.objects FK to auth.users would block account deletion: % (F9-02)', v_bad;
    end if;

    -- 1. seed.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-f9-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-f9-b@example.invalid');

    -- 2. as a: own folder insert works; other folder, wrong extension, nested path are blocked.
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    insert into storage.objects (bucket_id, name) values ('avatars', v_a::text || '/1732000000000.jpg');
    foreach v_text in array array[v_b::text || '/1.jpg', v_a::text || '/x.png', v_a::text || '/sub/1.jpg'] loop
      v_blocked := false;
      begin
        insert into storage.objects (bucket_id, name) values ('avatars', v_text);
      exception when insufficient_privilege then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'avatars: insert of % was not blocked for a (F9-02)', v_text;
      end if;
    end loop;

    -- 3. as b: a's object is invisible and not updatable. As a: visible and updatable.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_b), true);
    select count(*) into v_count from storage.objects
      where bucket_id = 'avatars' and name = v_a::text || '/1732000000000.jpg';
    if v_count <> 0 then
      reset role;
      raise exception 'avatars: b can see a''s object (F9-02)';
    end if;
    update storage.objects set metadata = '{}'::jsonb
      where bucket_id = 'avatars' and name = v_a::text || '/1732000000000.jpg';
    get diagnostics v_count = row_count;
    if v_count <> 0 then
      reset role;
      raise exception 'avatars: b updated % of a''s object(s) (F9-02)', v_count;
    end if;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    select count(*) into v_count from storage.objects
      where bucket_id = 'avatars' and name = v_a::text || '/1732000000000.jpg';
    if v_count <> 1 then
      reset role;
      raise exception 'avatars: a cannot see their own object (F9-02)';
    end if;
    update storage.objects set metadata = '{}'::jsonb
      where bucket_id = 'avatars' and name = v_a::text || '/1732000000000.jpg';
    get diagnostics v_count = row_count;
    if v_count <> 1 then
      reset role;
      raise exception 'avatars: a updated % of their own object(s) (expected 1) (F9-02)', v_count;
    end if;

    -- 3b. as a: renaming the object into b's folder or to a bad name is refused (update WITH CHECK).
    foreach v_text in array array[v_b::text || '/1.jpg', v_a::text || '/x.png'] loop
      v_blocked := false;
      begin
        update storage.objects set name = v_text
          where bucket_id = 'avatars' and name = v_a::text || '/1732000000000.jpg';
      exception when insufficient_privilege then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'avatars: a could rename their object to % (F9-02)', v_text;
      end if;
    end loop;

    -- 3c. anon cannot insert into avatars.
    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    v_blocked := false;
    begin
      insert into storage.objects (bucket_id, name)
        values ('avatars', v_a::text || '/1732000000001.jpg');
    exception when insufficient_privilege then
      v_blocked := true;
    end;
    if not v_blocked then
      reset role;
      raise exception 'avatars: anon insert was not blocked (F9-02)';
    end if;
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);

    -- 4. profiles constraints, as a.
    update public.profiles set avatar_url = v_a::text || '/1732000000000.jpg' where id = v_a;
    get diagnostics v_count = row_count;
    if v_count <> 1 then
      reset role;
      raise exception 'profiles: a could not set their own avatar_url (F9-02)';
    end if;
    foreach v_text in array array[v_b::text || '/1.jpg', 'https://evil.example/a.jpg', upper(v_a::text) || '/1.jpg'] loop
      v_blocked := false;
      begin
        update public.profiles set avatar_url = v_text where id = v_a;
      exception when check_violation then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'profiles: avatar_url % was accepted (F9-02)', v_text;
      end if;
    end loop;
    foreach v_text in array array['  ', ' Jo', E'Jo\n', E'\tJo', E'J\u0001o', repeat('x', 41)] loop
      v_blocked := false;
      begin
        update public.profiles set display_name = v_text where id = v_a;
      exception when check_violation then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'profiles: display_name "%" was accepted (F9-02)', v_text;
      end if;
    end loop;
    update public.profiles set display_name = 'Jordan Antonio' where id = v_a;
    get diagnostics v_count = row_count;
    if v_count <> 1 then
      reset role;
      raise exception 'profiles: a valid display_name was rejected (F9-02)';
    end if;

    -- 5. roll everything back.
    reset role;
    raise exception 'f9-02 probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- F9-03: favourite_artists RLS, name-shape constraint and account-deletion cascade.
-- Same sentinel pattern as F9-02: the inner block ends by raising WBPRB and catches only that,
-- so every row and the set local role / claims roll back on success and on failure.
do $$
declare
  v_a uuid := 'a9030000-0000-4000-8000-00000000000a';
  v_b uuid := 'b9030000-0000-4000-8000-00000000000b';
  v_count   int;
  v_blocked bool;
  v_text    text;
begin
  begin
    -- 0. catalog.
    if not (select relrowsecurity from pg_class where oid = 'public.favourite_artists'::regclass) then
      raise exception 'favourite_artists: RLS is not enabled (F9-03)';
    end if;
    select string_agg(policyname || ':' || cmd, ',' order by policyname) into v_text
      from pg_policies where schemaname = 'public' and tablename = 'favourite_artists';
    if v_text is distinct from
       'favourite_artists delete self:DELETE,favourite_artists insert self:INSERT,favourite_artists select self:SELECT' then
      raise exception 'favourite_artists policies are not the 3 named ones: % (F9-03)', v_text;
    end if;
    select count(*) into v_count from pg_constraint
      where conrelid = 'public.favourite_artists'::regclass and contype = 'c'
        and conname = 'favourite_artists_name_shape';
    if v_count <> 1 then
      raise exception 'favourite_artists_name_shape constraint missing (F9-03)';
    end if;

    -- 1. seed (profiles come from handle_new_user); b gets one row as postgres.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-f93-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-f93-b@example.invalid');
    insert into public.favourite_artists (user_id, artist_name) values (v_b, 'Night Fever');

    -- 2. as a: own inserts work, b's row is blocked, duplicate is a unique violation.
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    insert into public.favourite_artists (user_id, artist_name)
      values (v_a, 'Glass Coast'), (v_a, 'Night Fever');
    v_blocked := false;
    begin
      insert into public.favourite_artists (user_id, artist_name) values (v_b, 'Glass Coast');
    exception when insufficient_privilege then
      v_blocked := true;
    end;
    if not v_blocked then
      reset role;
      raise exception 'favourite_artists: a inserted a row for b (F9-03)';
    end if;
    v_blocked := false;
    begin
      insert into public.favourite_artists (user_id, artist_name) values (v_a, 'Glass Coast');
    exception when unique_violation then
      v_blocked := true;
    end;
    if not v_blocked then
      reset role;
      raise exception 'favourite_artists: duplicate (a, name) was accepted (F9-03)';
    end if;

    -- 3. name shape.
    foreach v_text in array array['', '  ', ' Glass', E'Glass\n', E'G\u0001x', repeat('x', 101)] loop
      v_blocked := false;
      begin
        insert into public.favourite_artists (user_id, artist_name) values (v_a, v_text);
      exception when check_violation then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'favourite_artists: name "%" was accepted (F9-03)', v_text;
      end if;
    end loop;
    insert into public.favourite_artists (user_id, artist_name) values (v_a, repeat('x', 100));
    delete from public.favourite_artists where user_id = v_a and artist_name = repeat('x', 100);

    -- 4. as b: a's rows are invisible, undeletable and not updatable.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_b), true);
    select count(*) into v_count from public.favourite_artists where user_id = v_a;
    if v_count <> 0 then
      reset role;
      raise exception 'favourite_artists: b can see % of a''s rows (F9-03)', v_count;
    end if;
    delete from public.favourite_artists where user_id = v_a;
    get diagnostics v_count = row_count;
    if v_count <> 0 then
      reset role;
      raise exception 'favourite_artists: b deleted % of a''s rows (F9-03)', v_count;
    end if;
    update public.favourite_artists set artist_name = 'Hijack' where user_id = v_a;
    get diagnostics v_count = row_count;
    if v_count <> 0 then
      reset role;
      raise exception 'favourite_artists: b updated % of a''s rows (F9-03)', v_count;
    end if;

    -- 5. as anon: no rows (a permission error also counts as a pass).
    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    begin
      select count(*) into v_count from public.favourite_artists;
      if v_count <> 0 then
        reset role;
        raise exception 'favourite_artists: anon can see % rows (F9-03)', v_count;
      end if;
    exception when insufficient_privilege then
      null;
    end;

    -- 6. as a: sees own 2 rows, deletes one.
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    select count(*) into v_count from public.favourite_artists;
    if v_count <> 2 then
      reset role;
      raise exception 'favourite_artists: a sees % rows (expected 2) (F9-03)', v_count;
    end if;
    delete from public.favourite_artists where user_id = v_a and artist_name = 'Glass Coast';
    get diagnostics v_count = row_count;
    if v_count <> 1 then
      reset role;
      raise exception 'favourite_artists: a deleted % rows (expected 1) (F9-03)', v_count;
    end if;

    -- 7. account deletion cascades; b's row survives.
    reset role;
    delete from auth.users where id = v_a;
    select count(*) into v_count from public.favourite_artists where user_id = v_a;
    if v_count <> 0 then
      raise exception 'favourite_artists: % rows survived a''s deletion (F9-03)', v_count;
    end if;
    select count(*) into v_count from public.favourite_artists where user_id = v_b;
    if v_count <> 1 then
      raise exception 'favourite_artists: b has % rows after a''s deletion (expected 1) (F9-03)', v_count;
    end if;

    raise exception 'f9-03 probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- Launch: blocks, reports and the objectionable-content filter (20261121130000_blocks_reports).
-- A and B follow each other and B has an everyone-visible wristband. A blocks B: the follows go,
-- neither sees the other's profile / wristbands / notifications or can follow back, and A's block
-- list shows B while B can't read A's block row. Unblocking restores visibility. Reports are
-- insert-only for your own reporter_id, rate-limited, and status is not client-writable. The
-- filter rejects objectionable usernames / notes but not innocent words that contain one.
do $$
declare
  v_a  uuid := gen_random_uuid();
  v_b  uuid := gen_random_uuid();
  v_e  uuid;
  v_wb uuid;
  v_count   int;
  v_blocked bool;
  v_i       int;
begin
  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-blk-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-blk-b@example.invalid');
  update public.profiles set username = 'probe_blk_a' where id = v_a;
  update public.profiles set username = 'probe_blk_b' where id = v_b;
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe Blocks', 'Probe Venue', '2026-01-01 00:00:00+00', 'probe-blk', 'probe-event-blk')
    returning id into v_e;
  insert into public.follows (follower_id, followee_id) values (v_a, v_b), (v_b, v_a);
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_b, v_e, 9, 'everyone') returning id into v_wb;

  -- 1. as a: block b. Follows in both directions are removed.
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
  insert into public.blocks (blocker_id, blocked_id) values (v_a, v_b);
  reset role;
  select count(*) into v_count from public.follows
    where (follower_id = v_a and followee_id = v_b) or (follower_id = v_b and followee_id = v_a);
  if v_count <> 0 then raise exception 'blocks: % follows survived the block (launch)', v_count; end if;

  -- 2. as a: b's profile and wristband are hidden; following b is rejected; b is in my list.
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
  select count(*) into v_count from public.profiles where id = v_b;
  if v_count <> 0 then reset role; raise exception 'blocks: blocker can still see the profile (launch)'; end if;
  select count(*) into v_count from public.wristbands where id = v_wb;
  if v_count <> 0 then reset role; raise exception 'blocks: blocker can still see the wristband (launch)'; end if;
  v_blocked := false;
  begin
    insert into public.follows (follower_id, followee_id) values (v_a, v_b);
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'blocks: blocker could follow (launch)'; end if;
  select count(*) into v_count from public.my_blocked_accounts() where id = v_b and username = 'probe_blk_b';
  if v_count <> 1 then reset role; raise exception 'blocks: my_blocked_accounts missing b (launch)'; end if;
  select count(*) into v_count from public.profiles where id = v_a;
  if v_count <> 1 then reset role; raise exception 'blocks: blocker lost their own profile (launch)'; end if;
  reset role;

  -- 3. as b: a is hidden too, b can't follow a, and can't read a's block row.
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_b), true);
  select count(*) into v_count from public.profiles where id = v_a;
  if v_count <> 0 then reset role; raise exception 'blocks: blocked user can see the blocker (launch)'; end if;
  select count(*) into v_count from public.blocks;
  if v_count <> 0 then reset role; raise exception 'blocks: blocked user can read the block row (launch)'; end if;
  v_blocked := false;
  begin
    insert into public.follows (follower_id, followee_id) values (v_b, v_a);
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'blocks: blocked user could follow back (launch)'; end if;
  select count(*) into v_count from public.wristbands where id = v_wb;
  if v_count <> 1 then reset role; raise exception 'blocks: owner lost their own wristband (launch)'; end if;
  reset role;

  -- 4. notifications from b are hidden from a. b's wristband (logged while a followed b) already
  -- gave a a first_wristband notification via the trigger.
  select count(*) into v_count from public.notifications where user_id = v_a and actor_id = v_b;
  if v_count = 0 then raise exception 'blocks: probe setup expected a notification for a (launch)'; end if;
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
  select count(*) into v_count from public.notifications where actor_id = v_b;
  if v_count <> 0 then reset role; raise exception 'blocks: notification from blocked user visible (launch)'; end if;

  -- 5. reports: own reporter_id only, status not writable, nothing readable.
  insert into public.reports (reporter_id, reported_user_id, wristband_id, reason, details)
    values (v_a, v_b, v_wb, 'harassment', 'probe');
  v_blocked := false;
  begin
    insert into public.reports (reporter_id, reported_user_id, reason) values (v_b, v_a, 'spam');
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'reports: forged reporter_id accepted (launch)'; end if;
  v_blocked := false;
  begin
    insert into public.reports (reporter_id, reported_user_id, reason, status) values (v_a, v_b, 'spam', 'dismissed');
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'reports: client set status (launch)'; end if;
  v_blocked := false;
  begin
    select count(*) into v_count from public.reports;
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'reports: client could read reports (launch)'; end if;
  -- 19 more succeed (20 a day), the 21st is refused.
  for v_i in 1..19 loop
    insert into public.reports (reporter_id, reported_user_id, reason) values (v_a, v_b, 'spam');
  end loop;
  v_blocked := false;
  begin
    insert into public.reports (reporter_id, reported_user_id, reason) values (v_a, v_b, 'spam');
  exception when sqlstate '53400' then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'reports: daily limit not enforced (launch)'; end if;

  -- 6. unblock: b is visible again.
  delete from public.blocks where blocker_id = v_a and blocked_id = v_b;
  select count(*) into v_count from public.profiles where id = v_b;
  if v_count <> 1 then reset role; raise exception 'blocks: unblocked profile still hidden (launch)'; end if;

  -- 7. filter: objectionable username and note rejected, innocent words allowed.
  v_blocked := false;
  begin
    update public.profiles set username = 'k.k.k' where id = v_a;
  exception when check_violation then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'filter: objectionable username accepted (launch)'; end if;
  v_blocked := false;
  begin
    update public.profiles set display_name = 'Total Cunt Show' where id = v_a;
  exception when check_violation then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'filter: objectionable display name accepted (launch)'; end if;
  update public.profiles set display_name = 'Scunthorpe Fan' where id = v_a;
  get diagnostics v_count = row_count;
  if v_count <> 1 then reset role; raise exception 'filter: innocent display name rejected (launch)'; end if;
  -- mild words and a real surname are fine in a display name.
  update public.profiles set display_name = 'Heil Shit' where id = v_a;
  get diagnostics v_count = row_count;
  if v_count <> 1 then reset role; raise exception 'filter: mild display name rejected (launch)'; end if;
  -- notes are saved and flagged, never rejected; a clean note is not flagged.
  insert into public.wristbands (user_id, event_id, score, note) values (v_a, v_e, 3, 'what a Nazi_party mess')
    returning id into v_wb;
  select count(*) into v_count from public.wristbands where id = v_wb and note_hidden;
  if v_count <> 1 then reset role; raise exception 'filter: flagged note not hidden (launch)'; end if;
  -- a client cannot clear the flag, directly or by rewriting the note to the same text.
  v_blocked := false;
  begin
    update public.wristbands set note_hidden = false where id = v_wb;
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'filter: client cleared note_hidden (launch)'; end if;
  update public.wristbands set note = 'what a Nazi_party mess', score = 4 where id = v_wb;
  select count(*) into v_count from public.wristbands where id = v_wb and note_hidden;
  if v_count <> 1 then reset role; raise exception 'filter: note rewrite cleared the flag (launch)'; end if;
  update public.wristbands set note = 'lovely night' where id = v_wb;
  select count(*) into v_count from public.wristbands where id = v_wb and not note_hidden;
  if v_count <> 1 then reset role; raise exception 'filter: clean note still hidden (launch)'; end if;
  reset role;

  -- 8. catalog: filter terms and helpers are not reachable through the API roles.
  if has_schema_privilege('authenticated', 'moderation', 'usage')
     or has_schema_privilege('anon', 'moderation', 'usage') then
    raise exception 'filter: moderation schema is reachable by API roles (launch)';
  end if;
  if has_function_privilege('anon', 'public.my_blocked_accounts()', 'execute') then
    raise exception 'blocks: anon can call my_blocked_accounts (launch)';
  end if;

  delete from auth.users where id in (v_a, v_b);
  delete from public.events where id = v_e;
exception when others then
  reset role;
  delete from auth.users where id in (v_a, v_b);
  delete from public.events where source = 'probe-blk';
  raise;
end
$$ language plpgsql;

-- Launch: push tokens, data export and the import bookkeeping table.
-- A registers a token; B registering the same phone moves it to B (A then sees nothing); A can't
-- unregister B's token; malformed tokens are rejected. export_my_data returns only the caller's
-- data (email, profile, wristbands) and is not callable by anon. event_import_runs is invisible.
do $$
declare
  v_a  uuid := gen_random_uuid();
  v_b  uuid := gen_random_uuid();
  v_e  uuid;
  v_token text := repeat('ab', 32);
  v_count   int;
  v_blocked bool;
  v_export  jsonb;
begin
  insert into auth.users (id, aud, role, email)
    values (v_a, 'authenticated', 'authenticated', 'rls-probe-exp-a@example.invalid'),
           (v_b, 'authenticated', 'authenticated', 'rls-probe-exp-b@example.invalid');
  update public.profiles set username = 'probe_exp_a', display_name = 'Probe A' where id = v_a;
  update public.profiles set username = 'probe_exp_b' where id = v_b;
  insert into public.events (name, venue_name, starts_at, source, source_id, source_url)
    values ('RLS Probe Export', 'Probe Venue', '2026-01-01 00:00:00+00', 'probe-exp', 'probe-event-exp',
            'https://example.com/e')
    returning id into v_e;
  insert into public.wristbands (user_id, event_id, score, note) values (v_a, v_e, 8, 'great night');
  insert into public.wristbands (user_id, event_id, score, note) values (v_b, v_e, 2, 'b private note');

  -- 1. a registers the token (uppercase is normalised).
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
  perform public.register_push_token(upper(v_token), 'sandbox');
  select count(*) into v_count from public.push_tokens where token = v_token and user_id = v_a;
  if v_count <> 1 then reset role; raise exception 'push: register failed (launch)'; end if;
  v_blocked := false;
  begin
    perform public.register_push_token('not-a-token', 'sandbox');
  exception when check_violation then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'push: malformed token accepted (launch)'; end if;
  v_blocked := false;
  begin
    insert into public.push_tokens (token, user_id, environment) values (repeat('cd', 32), v_a, 'sandbox');
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'push: direct insert allowed (launch)'; end if;

  -- 2. export as a: own data only.
  v_export := public.export_my_data();
  if v_export #>> '{account,email}' <> 'rls-probe-exp-a@example.invalid'
     or v_export #>> '{profile,username}' <> 'probe_exp_a'
     or jsonb_array_length(v_export -> 'wristbands') <> 1
     or v_export #>> '{wristbands,0,note}' <> 'great night'
     or (v_export ->> 'push_devices')::int <> 1 then
    reset role; raise exception 'export: unexpected content % (launch)', v_export;
  end if;
  if v_export::text like '%b private note%' then
    reset role; raise exception 'export: leaked another user''s note (launch)';
  end if;
  reset role;

  -- 3. b registers the same phone: the token moves to b; a sees nothing and can't remove it.
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_b), true);
  perform public.register_push_token(v_token, 'production');
  reset role;
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
  select count(*) into v_count from public.push_tokens;
  if v_count <> 0 then reset role; raise exception 'push: previous owner still sees the token (launch)'; end if;
  perform public.unregister_push_token(v_token);
  v_blocked := false;
  begin
    select count(*) into v_count from public.event_import_runs;
  exception when insufficient_privilege then v_blocked := true;
  end;
  if not v_blocked then reset role; raise exception 'imports: client can read import runs (launch)'; end if;
  reset role;
  select count(*) into v_count from public.push_tokens where token = v_token and user_id = v_b;
  if v_count <> 1 then raise exception 'push: a removed b''s token (launch)'; end if;

  -- 4. b signs out: token gone.
  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_b), true);
  perform public.unregister_push_token(v_token);
  reset role;
  select count(*) into v_count from public.push_tokens where token = v_token;
  if v_count <> 0 then raise exception 'push: unregister did not remove the token (launch)'; end if;

  -- 5. catalog.
  if has_function_privilege('anon', 'public.export_my_data()', 'execute')
     or has_function_privilege('anon', 'public.register_push_token(text, text)', 'execute') then
    raise exception 'launch: anon can call export / push functions (launch)';
  end if;

  delete from auth.users where id in (v_a, v_b);
  delete from public.events where id = v_e;
exception when others then
  reset role;
  delete from auth.users where id in (v_a, v_b);
  delete from public.events where source = 'probe-exp';
  raise;
end
$$ language plpgsql;

-- DF-1: events.artist_name / tour_name. Additive columns with shape checks and a lower() index;
-- RLS and policies must be exactly as before. Sentinel pattern as above: the inner block ends by
-- raising WBPRB so probe rows and role changes roll back on success and on failure.
do $$
declare
  v_count   int;
  v_text    text;
  v_bad     text;
  v_column  text;
  v_blocked bool;
begin
  begin
    -- 1. columns exist and are nullable.
    select count(*) into v_count from information_schema.columns
      where table_schema = 'public' and table_name = 'events'
        and column_name in ('artist_name', 'tour_name') and is_nullable = 'YES' and data_type = 'text';
    if v_count <> 2 then
      raise exception 'events: artist_name/tour_name missing or not nullable text (DF-1)';
    end if;

    -- 2. index.
    select count(*) into v_count from pg_indexes
      where schemaname = 'public' and indexname = 'events_artist_name_lower_idx';
    if v_count <> 1 then
      raise exception 'events_artist_name_lower_idx missing (DF-1)';
    end if;

    -- 3. policies unchanged.
    select string_agg(policyname, ',' order by policyname) into v_text
      from pg_policies where schemaname = 'public' and tablename = 'events';
    if v_text is distinct from 'events select anon,events select authenticated' then
      raise exception 'events policies changed: % (DF-1)', v_text;
    end if;

    -- 4. shape checks, both columns: NULL passes, each bad value raises check_violation.
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('DF-1 probe', 'Probe Venue', now(), 'rls-probe', 'df1-null');
    foreach v_column in array array['artist_name', 'tour_name'] loop
      foreach v_bad in array array[' padded', '', repeat('a', 101), 'a' || E'\n' || 'b'] loop
        begin
          execute format(
            'insert into public.events (name, venue_name, starts_at, source, source_id, %I)
             values (''DF-1 probe'', ''Probe Venue'', now(), ''rls-probe'', ''df1-bad'', %L)',
            v_column, v_bad);
          raise exception 'events.% accepted a bad value (DF-1)', v_column;
        exception when check_violation then
          null;
        end;
      end loop;
    end loop;

    -- 5. search_events returns the new column.
    select count(*) into v_count from public.search_events('crim') where artist_name is not null;
    if v_count < 1 then
      raise exception 'search_events(crim) returned no artist_name (DF-1)';
    end if;

    -- 6. no client write: authenticated and anon updates affect 0 rows (or raise); insert raises.
    foreach v_text in array array['authenticated', 'anon'] loop
      v_blocked := false;
      execute format('set local role %I', v_text);
      perform set_config('request.jwt.claims',
        format('{"sub":"%s","role":"%s"}', gen_random_uuid(), v_text), true);
      begin
        update public.events set artist_name = 'x' where source = 'seed';
        get diagnostics v_count = row_count;
        v_blocked := v_count = 0;
      exception when insufficient_privilege then
        v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception '% updated events.artist_name (DF-1)', v_text;
      end if;
      v_blocked := false;
      begin
        insert into public.events (name, venue_name, starts_at, source, source_id, artist_name)
          values ('DF-1 probe', 'Probe Venue', now(), 'rls-probe', 'df1-client', 'x');
      exception when insufficient_privilege then
        v_blocked := true;
      end;
      reset role;
      if not v_blocked then
        raise exception '% inserted into events (DF-1)', v_text;
      end if;
    end loop;

    raise exception 'df-1 probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- DF-2a: wristband photos (20261122120000_wristband_photos): private bucket, table RLS, storage
-- policies, caps, blocks, cascades and export. Same sentinel pattern as F9-02: the inner block
-- ends by raising WBPRB and catches only that, so the subtransaction rollback undoes every insert
-- (users, events, wristbands, rows, storage objects). No storage deletes. Any other error fails CI.
-- a owns wf (friends) and we (everyone); b follows a; c is a stranger; d follows a, then a blocks d.
do $$
declare
  v_a  uuid := 'a2000000-0000-4000-8000-00000000000a';
  v_b  uuid := 'b2000000-0000-4000-8000-00000000000b';
  v_c  uuid := 'c2000000-0000-4000-8000-00000000000c';
  v_d  uuid := 'd2000000-0000-4000-8000-00000000000d';
  v_e1 uuid;
  v_e2 uuid;
  v_wf uuid;
  v_we uuid;
  v_count   int;
  v_count2  int;
  v_blocked bool;
  v_text    text;
  v_export  jsonb;
  v_pf      text;
  v_pe      text;
begin
  begin
    -- 0. catalog.
    if to_regclass('storage.objects') is null or to_regclass('storage.buckets') is null then
      raise exception 'storage schema missing in the CI database (DF-2a)';
    end if;
    select count(*) into v_count from storage.buckets
      where id = 'wristband-photos' and not public and file_size_limit = 1572864
        and allowed_mime_types = array['image/jpeg'];
    if v_count <> 1 then
      raise exception 'wristband-photos bucket must be private, 1572864 bytes, image/jpeg only (DF-2a)';
    end if;
    select string_agg(policyname || ':' || cmd, ',' order by policyname) into v_text
      from pg_policies
      where schemaname = 'storage' and tablename = 'objects' and policyname like 'wristband photos %';
    if v_text is distinct from
       'wristband photos delete own:DELETE,wristband photos insert own:INSERT,wristband photos select visible:SELECT' then
      raise exception 'wristband photos storage policies are not the 3 named ones: % (DF-2a)', v_text;
    end if;
    select string_agg(policyname || ':' || cmd, ',' order by policyname) into v_text
      from pg_policies where schemaname = 'public' and tablename = 'wristband_photos';
    if v_text is distinct from
       'wristband_photos delete own:DELETE,wristband_photos insert own:INSERT,wristband_photos select visible:SELECT' then
      raise exception 'wristband_photos policies are not the 3 named ones: % (DF-2a)', v_text;
    end if;
    select count(*) into v_count from pg_class
      where oid = 'public.wristband_photos'::regclass and relrowsecurity;
    if v_count <> 1 then raise exception 'wristband_photos has no RLS (DF-2a)'; end if;
    if has_table_privilege('authenticated', 'public.wristband_photos', 'update')
       or has_table_privilege('anon', 'public.wristband_photos', 'update') then
      raise exception 'wristband_photos is updatable by an API role (DF-2a)';
    end if;
    select count(*) into v_count from pg_constraint
      where conrelid = 'public.wristband_photos'::regclass and contype = 'f' and confdeltype = 'c'
        and confrelid in ('public.wristbands'::regclass, 'public.profiles'::regclass);
    if v_count <> 2 then
      raise exception 'wristband_photos FKs to wristbands and profiles must both cascade (DF-2a)';
    end if;
    -- The delete policy can't be behavior-tested (delete guard): pin its shape instead.
    select qual into v_text from pg_policies
      where schemaname = 'storage' and tablename = 'objects' and policyname = 'wristband photos delete own';
    if v_text is null or v_text not like '%foldername%' or v_text not like '%auth.uid()%' then
      raise exception 'wristband photos delete policy is not folder-scoped: % (DF-2a)', v_text;
    end if;
    if has_function_privilege('anon', 'public.wristband_photo_object_exists(text)', 'execute') then
      raise exception 'anon can call wristband_photo_object_exists (DF-2a)';
    end if;

    -- 1. seed: users, two events, two wristbands, follows.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-df2-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-df2-b@example.invalid'),
             (v_c, 'authenticated', 'authenticated', 'rls-probe-df2-c@example.invalid'),
             (v_d, 'authenticated', 'authenticated', 'rls-probe-df2-d@example.invalid');
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('RLS Probe DF-2 one', 'Probe Venue', '2026-01-01 00:00:00+00', 'probe-df2', 'probe-event-df2-1')
      returning id into v_e1;
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('RLS Probe DF-2 two', 'Probe Venue', '2026-01-02 00:00:00+00', 'probe-df2', 'probe-event-df2-2')
      returning id into v_e2;
    insert into public.wristbands (user_id, event_id, score, visibility)
      values (v_a, v_e1, 7, 'friends') returning id into v_wf;
    insert into public.wristbands (user_id, event_id, score, visibility)
      values (v_a, v_e2, 8, 'everyone') returning id into v_we;
    insert into public.follows (follower_id, followee_id) values (v_b, v_a), (v_d, v_a);
    v_pf := v_a::text || '/' || v_wf::text || '_';
    v_pe := v_a::text || '/' || v_we::text || '_';

    -- 2. as a: objects 1..4 + extras 5, 6 on wf and 1 on we; rows at positions 0..3 and we 0.
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    insert into storage.objects (bucket_id, name)
      select 'wristband-photos', v_pf || i || '.jpg' from generate_series(1, 6) i;
    insert into storage.objects (bucket_id, name) values ('wristband-photos', v_pe || '1.jpg');
    insert into public.wristband_photos (wristband_id, owner_id, path, position)
      select v_wf, v_a, v_pf || (i + 1) || '.jpg', i from generate_series(0, 3) i;
    insert into public.wristband_photos (wristband_id, owner_id, path, position)
      values (v_we, v_a, v_pe || '1.jpg', 0);
    select count(*) into v_count from public.wristband_photos where owner_id = v_a;
    if v_count <> 5 then
      reset role;
      raise exception 'wristband_photos: a sees % of their 5 rows (DF-2a)', v_count;
    end if;

    -- 2b. cap: position 4, a reused slot, a missing object and a foreign folder are all refused.
    v_blocked := false;
    begin
      insert into public.wristband_photos (wristband_id, owner_id, path, position)
        values (v_wf, v_a, v_pf || '5.jpg', 4);
    exception when check_violation then v_blocked := true;
    end;
    if not v_blocked then reset role; raise exception 'wristband_photos: position 4 accepted (DF-2a)'; end if;
    v_blocked := false;
    begin
      insert into public.wristband_photos (wristband_id, owner_id, path, position)
        values (v_wf, v_a, v_pf || '6.jpg', 0);
    exception when unique_violation then v_blocked := true;
    end;
    if not v_blocked then reset role; raise exception 'wristband_photos: reused position accepted (DF-2a)'; end if;
    v_blocked := false;
    begin
      insert into public.wristband_photos (wristband_id, owner_id, path, position)
        values (v_we, v_a, v_pe || '99.jpg', 1);
    exception when insufficient_privilege then v_blocked := true;
    end;
    if not v_blocked then reset role; raise exception 'wristband_photos: row without an object accepted (DF-2a)'; end if;
    v_blocked := false;
    begin
      insert into public.wristband_photos (wristband_id, owner_id, path, position)
        values (v_we, v_a, v_b::text || '/' || v_we::text || '_1.jpg', 1);
    exception when insufficient_privilege or check_violation then v_blocked := true;
    end;
    if not v_blocked then reset role; raise exception 'wristband_photos: row with a foreign-folder path accepted (DF-2a)'; end if;

    if not public.wristband_photo_object_exists(v_pe || '1.jpg') then
      reset role;
      raise exception 'wristband_photos: helper missed a''s own object (DF-2a)';
    end if;

    -- 3. as c: cannot add objects or rows to a's wristbands.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_c), true);
    foreach v_text in array array[v_pf || '7.jpg', v_c::text || '/' || v_wf::text || '_1.jpg'] loop
      v_blocked := false;
      begin
        insert into storage.objects (bucket_id, name) values ('wristband-photos', v_text);
      exception when insufficient_privilege then v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'wristband_photos: c could insert object % (DF-2a)', v_text;
      end if;
    end loop;
    -- Free slot (v_we position 1) and well-formed paths, so only the insert policy can refuse.
    foreach v_text in array array[v_c::text, v_a::text] loop
      v_blocked := false;
      begin
        insert into public.wristband_photos (wristband_id, owner_id, path, position)
          values (v_we, v_text::uuid, v_text || '/' || v_we::text || '_2.jpg', 1);
      exception when insufficient_privilege then v_blocked := true;
      end;
      if not v_blocked then
        reset role;
        raise exception 'wristband_photos: c could insert a row with owner % (DF-2a)', v_text;
      end if;
    end loop;

    if public.wristband_photo_object_exists(v_pe || '1.jpg') then
      reset role;
      raise exception 'wristband_photos: helper revealed another user''s object to c (DF-2a)';
    end if;

    -- 4. friends-only wf: stranger c sees nothing (row and object), follower b sees all 4.
    -- Objects 5 and 6 are unregistered, so even the 4 registered ones are all b can see.
    select count(*) into v_count from public.wristband_photos where wristband_id = v_wf;
    select count(*) into v_count2 from storage.objects
      where bucket_id = 'wristband-photos' and starts_with(name, v_pf);
    if v_count <> 0 or v_count2 <> 0 then
      reset role;
      raise exception 'wristband_photos: stranger sees friends-only photo (% rows, % objects) (DF-2a)', v_count, v_count2;
    end if;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_b), true);
    select count(*) into v_count from public.wristband_photos where wristband_id = v_wf;
    select count(*) into v_count2 from storage.objects
      where bucket_id = 'wristband-photos' and starts_with(name, v_pf);
    if v_count <> 4 or v_count2 <> 4 then
      reset role;
      raise exception 'wristband_photos: follower sees % rows, % objects of friends-only photos (expected 4, 4) (DF-2a)', v_count, v_count2;
    end if;
    -- b can't delete a's rows.
    delete from public.wristband_photos where wristband_id = v_wf;
    get diagnostics v_count = row_count;
    if v_count <> 0 then reset role; raise exception 'wristband_photos: b deleted % of a''s rows (DF-2a)', v_count; end if;

    -- 5. everyone wristband we: c sees the row and the object.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_c), true);
    select count(*) into v_count from public.wristband_photos where wristband_id = v_we;
    select count(*) into v_count2 from storage.objects
      where bucket_id = 'wristband-photos' and starts_with(name, v_pe);
    if v_count <> 1 or v_count2 <> 1 then
      reset role;
      raise exception 'wristband_photos: stranger sees % rows, % objects of an everyone photo (expected 1, 1) (DF-2a)', v_count, v_count2;
    end if;

    -- 6. blocks, a -> d. Before the block d (a follower) sees wf and we; after it, nothing.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_d), true);
    select count(*) into v_count from public.wristband_photos;
    if v_count <> 5 then
      reset role;
      raise exception 'wristband_photos: d sees % rows before the block (expected 5) (DF-2a)', v_count;
    end if;
    reset role;
    insert into public.blocks (blocker_id, blocked_id) values (v_a, v_d);
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_d), true);
    select count(*) into v_count from public.wristband_photos;
    select count(*) into v_count2 from storage.objects where bucket_id = 'wristband-photos';
    if v_count <> 0 or v_count2 <> 0 then
      reset role;
      raise exception 'wristband_photos: blocked d sees % rows, % objects (DF-2a)', v_count, v_count2;
    end if;
    -- and the other direction: c blocks a, so c no longer sees the everyone photo.
    reset role;
    delete from public.blocks where blocker_id = v_a and blocked_id = v_d;
    insert into public.blocks (blocker_id, blocked_id) values (v_c, v_a);
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_c), true);
    select count(*) into v_count from public.wristband_photos;
    select count(*) into v_count2 from storage.objects where bucket_id = 'wristband-photos';
    if v_count <> 0 or v_count2 <> 0 then
      reset role;
      raise exception 'wristband_photos: a user who blocked the owner sees % rows, % objects (DF-2a)', v_count, v_count2;
    end if;
    reset role;
    delete from public.blocks where blocker_id = v_c and blocked_id = v_a;

    -- 7. anon sees nothing (no policy, or no privilege at all).
    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    v_count := 0;
    v_count2 := 0;
    begin
      select count(*) into v_count from public.wristband_photos;
    exception when insufficient_privilege then null;
    end;
    begin
      select count(*) into v_count2 from storage.objects where bucket_id = 'wristband-photos';
    exception when insufficient_privilege then null;
    end;
    if v_count <> 0 or v_count2 <> 0 then
      reset role;
      raise exception 'wristband_photos: anon sees % rows, % objects (DF-2a)', v_count, v_count2;
    end if;

    -- 8. as a: no UPDATE; delete one row.
    set local role authenticated;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    v_blocked := false;
    begin
      update public.wristband_photos set position = 2 where wristband_id = v_wf;
    exception when insufficient_privilege then v_blocked := true;
    end;
    if not v_blocked then reset role; raise exception 'wristband_photos: client UPDATE allowed (DF-2a)'; end if;
    delete from public.wristband_photos where wristband_id = v_wf and position = 3;
    get diagnostics v_count = row_count;
    if v_count <> 1 then reset role; raise exception 'wristband_photos: a deleted % rows (expected 1) (DF-2a)', v_count; end if;
    -- the freed slot can be reused by the (still existing) object 5.
    insert into public.wristband_photos (wristband_id, owner_id, path, position)
      values (v_wf, v_a, v_pf || '5.jpg', 3);
    delete from public.wristband_photos where wristband_id = v_wf and position = 3;

    -- 9. export: a's 3 wf rows plus we's 1, only a's paths; b has none.
    v_export := public.export_my_data() -> 'wristband_photos';
    if jsonb_array_length(v_export) <> 4 or v_export::text like '%' || v_b::text || '%'
       or exists (select 1 from jsonb_array_elements(v_export) e
                  where (e ->> 'path') not like v_a::text || '/%') then
      reset role;
      raise exception 'export: unexpected wristband_photos % (DF-2a)', v_export;
    end if;
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_b), true);
    if jsonb_array_length(public.export_my_data() -> 'wristband_photos') <> 0 then
      reset role;
      raise exception 'export: b''s export contains photos (DF-2a)';
    end if;

    -- 10. cascades: deleting we removes its row; deleting a's account removes the rest.
    perform set_config('request.jwt.claims',
      format('{"sub":"%s","role":"authenticated"}', v_a), true);
    delete from public.wristbands where id = v_we;
    reset role;
    select count(*) into v_count from public.wristband_photos where wristband_id = v_we;
    if v_count <> 0 then raise exception 'wristband_photos: % rows survived their wristband (DF-2a)', v_count; end if;
    select count(*) into v_count from public.wristband_photos where owner_id = v_a;
    if v_count <> 3 then raise exception 'wristband_photos: a has % rows before account deletion (expected 3) (DF-2a)', v_count; end if;
    delete from auth.users where id = v_a;
    select count(*) into v_count from public.wristband_photos where owner_id = v_a;
    if v_count <> 0 then raise exception 'wristband_photos: % rows survived account deletion (DF-2a)', v_count; end if;

    -- 11. roll everything back.
    raise exception 'df-2a probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- Event harvest (20261126120000_event_harvest.sql): ingest_events merging, budgets, the city
-- queue, events_near and client lockdown.
do $$
declare
  v_result jsonb;
  v_count  int;
  v_id     uuid;
  v_row    record;
  v_job    jsonb;
  v_ok     boolean;
  v_blocked boolean;
begin
  -- 0. lockdown: clients can't touch the harvest tables or the writer functions.
  if has_function_privilege('authenticated', 'public.ingest_events(jsonb)', 'execute')
     or has_function_privilege('anon', 'public.ingest_events(jsonb)', 'execute')
     or has_function_privilege('authenticated', 'public.take_api_budget(text, int, int)', 'execute')
     or has_function_privilege('authenticated', 'public.harvest_next(text)', 'execute') then
    raise exception 'harvest: clients can execute service-only functions (harvest)';
  end if;
  if not has_function_privilege('anon', 'public.events_near(double precision, double precision, double precision, timestamptz, timestamptz, int)', 'execute') then
    raise exception 'harvest: anon cannot call events_near (harvest)';
  end if;
  set local role authenticated;
  v_blocked := false;
  begin
    select count(*) into v_count from public.harvest_state;
  exception when insufficient_privilege then v_blocked := true;
  end;
  reset role;
  if not v_blocked then raise exception 'harvest: authenticated can read harvest_state (harvest)'; end if;

  -- 1. a Ticketmaster show is inserted, then refreshed (not duplicated).
  v_result := public.ingest_events('[{"source":"ticketmaster","source_id":"tm-probe-1","name":"Probe Band","venue_name":"Rogers Place","venue_city":"Edmonton","venue_region":"AB","venue_country":"CA","venue_lat":53.5469,"venue_lng":-113.4979,"starts_at":"2027-03-02T03:00:00Z","local_date":"2027-03-01","artist_name":"Probe Band","source_url":"https://www.ticketmaster.ca/probe"}]'::jsonb);
  if (v_result ->> 'inserted')::int <> 1 then raise exception 'ingest: first insert %', v_result; end if;
  v_result := public.ingest_events('[{"source":"ticketmaster","source_id":"tm-probe-1","name":"Probe Band Live","venue_name":"Rogers Place","starts_at":"2027-03-02T03:00:00Z","local_date":"2027-03-01","artist_name":"Probe Band"}]'::jsonb);
  if (v_result ->> 'updated')::int <> 1 then raise exception 'ingest: refresh %', v_result; end if;
  select name, venue_city into v_row from public.events where source = 'ticketmaster' and source_id = 'tm-probe-1';
  if v_row.name <> 'Probe Band Live' or v_row.venue_city <> 'Edmonton' then
    raise exception 'ingest: refresh lost or wrong data (% / %)', v_row.name, v_row.venue_city;
  end if;

  -- 2. the same show from SeatGeek (different venue spelling, same artist / day / city) merges.
  v_result := public.ingest_events('[{"source":"seatgeek","source_id":"sg-probe-1","name":"PROBE BAND","venue_name":"Rogers Place - Edmonton","venue_city":"Edmonton","starts_at":"2027-03-02T03:30:00Z","local_date":"2027-03-01","artist_name":"Probe Band","tour_name":"Probe Tour","source_url":"https://seatgeek.com/probe"}]'::jsonb);
  if (v_result ->> 'merged')::int <> 1 then raise exception 'ingest: cross-source merge %', v_result; end if;
  select count(*) into v_count from public.events where lower(artist_name) = 'probe band';
  if v_count <> 1 then raise exception 'ingest: % rows after merge (expected 1)', v_count; end if;
  select tour_name, source_url into v_row from public.events where source_id = 'tm-probe-1';
  if v_row.tour_name <> 'Probe Tour' or v_row.source_url <> 'https://www.ticketmaster.ca/probe' then
    raise exception 'ingest: merge should fill the gap (tour) but keep the first link (% / %)', v_row.tour_name, v_row.source_url;
  end if;

  -- 3. same artist, next night / another city: separate shows.
  v_result := public.ingest_events('[
    {"source":"setlistfm","source_id":"sl-probe-1","name":"Probe Band","venue_name":"Rogers Place","venue_city":"Edmonton","starts_at":"2027-03-02T12:00:00Z","local_date":"2027-03-02","artist_name":"Probe Band"},
    {"source":"setlistfm","source_id":"sl-probe-2","name":"Probe Band","venue_name":"Scotiabank Saddledome","venue_city":"Calgary","starts_at":"2027-03-01T12:00:00Z","local_date":"2027-03-01","artist_name":"Probe Band","venue_lat":51.0373,"venue_lng":-114.0519},
    {"source":"setlistfm","source_id":"sl-probe-bad","name":"No Venue","starts_at":"2027-03-01T12:00:00Z"},
    {"source":"setlistfm","source_id":"sl-probe-bad2","name":"Bad Date","venue_name":"Hall","starts_at":"not a date"}
  ]'::jsonb);
  if (v_result ->> 'inserted')::int <> 2 or (v_result ->> 'skipped')::int <> 2 then
    raise exception 'ingest: next night / other city / bad rows %', v_result;
  end if;

  -- 4. a past show known only to setlist.fm (city-centre coordinates) gets the venue's own
  -- coordinates when Ticketmaster reports the same show.
  perform public.ingest_events('[{"source":"setlistfm","source_id":"sl-probe-3","name":"Old Band","venue_name":"Midway Music Hall","venue_city":"Edmonton","starts_at":"2024-05-01T12:00:00Z","local_date":"2024-05-01","artist_name":"Old Band","venue_lat":53.55,"venue_lng":-113.47}]'::jsonb);
  v_result := public.ingest_events('[{"source":"ticketmaster","source_id":"tm-probe-3","name":"Old Band","venue_name":"Midway","venue_city":"Edmonton","starts_at":"2024-05-02T02:00:00Z","local_date":"2024-05-01","artist_name":"Old Band","venue_lat":53.4985,"venue_lng":-113.497}]'::jsonb);
  select venue_lat into v_row from public.events where source_id = 'sl-probe-3';
  if (v_result ->> 'merged')::int <> 1 or v_row.venue_lat <> 53.4985 then
    raise exception 'ingest: venue coordinates should replace city-centre ones (% / %)', v_result, v_row.venue_lat;
  end if;

  -- 5. budgets: a limit of 2 allows two calls, then refuses (and doesn't count the refusal).
  delete from public.api_usage where source = 'probe';
  if not public.take_api_budget('probe', 1, 2) or not public.take_api_budget('probe', 1, 2) then
    raise exception 'budget: refused within the limit (harvest)';
  end if;
  if public.take_api_budget('probe', 1, 2) then raise exception 'budget: allowed over the limit (harvest)'; end if;
  select calls into v_count from public.api_usage where source = 'probe';
  if v_count <> 2 then raise exception 'budget: counted % calls (expected 2)', v_count; end if;
  delete from public.api_usage where source = 'probe';

  -- 6. the queue: Edmonton first; once saved for later, the next city comes up.
  v_job := public.harvest_next('seatgeek');
  if v_job ->> 'name' <> 'Edmonton' then raise exception 'queue: first job is % (expected Edmonton)', v_job ->> 'name'; end if;
  perform public.harvest_save('seatgeek', (v_job ->> 'city_id')::int, '{"page":1}'::jsonb, now() + interval '1 day', true, 42, 3, null);
  v_job := public.harvest_next('seatgeek');
  if v_job ->> 'name' <> 'Calgary' then raise exception 'queue: second job is % (expected Calgary)', v_job ->> 'name'; end if;
  select imported, calls, backfilled into v_row from public.harvest_state hs
    join public.harvest_cities c on c.id = hs.city_id where hs.source = 'seatgeek' and c.name = 'Edmonton';
  if v_row.imported <> 42 or v_row.calls <> 3 or not v_row.backfilled then raise exception 'queue: save not recorded'; end if;
  select count(*) into v_count from public.harvest_cities where enabled;
  if v_count < 50 then raise exception 'queue: only % cities seeded', v_count; end if;
  v_ok := (public.harvest_config() ->> 'room')::boolean;
  if not v_ok then raise exception 'config: no room on an empty test database'; end if;

  -- 7. events_near: Edmonton shows within 50 km, not Calgary (~280 km away), as anon.
  set local role anon;
  select count(*) into v_count from public.events_near(53.5461, -113.4938, 50, null)
    where artist_name in ('Probe Band', 'Old Band');
  if v_count <> 2 then reset role; raise exception 'events_near: % Edmonton probe shows (expected 2)', v_count; end if;
  select count(*) into v_count from public.events_near(53.5461, -113.4938, 50, null) where source_id = 'sl-probe-2';
  if v_count <> 0 then reset role; raise exception 'events_near: Calgary show inside a 50 km Edmonton radius'; end if;
  select count(*) into v_count from public.events_near(51.0447, -114.0719, 30, null) where source_id = 'sl-probe-2';
  if v_count <> 1 then reset role; raise exception 'events_near: Calgary show missing near Calgary'; end if;
  reset role;

  delete from public.events where source_id like '%-probe-%';
  delete from public.harvest_state;
exception when others then
  reset role;
  delete from public.events where source_id like '%-probe-%';
  delete from public.harvest_state;
  delete from public.api_usage where source = 'probe';
  raise;
end
$$ language plpgsql;

-- 20261127120000_setlist_same_show.sql: a second setlist.fm setlist for the same artist / day /
-- venue merges; a different venue stays separate; Ticketmaster early and late shows stay apart.
do $$
declare
  v_result jsonb;
  v_count  int;
begin
  v_result := public.ingest_events('[
    {"source":"setlistfm","source_id":"same-probe-1","name":"Probe Kiss","venue_name":"Probe Dome","venue_city":"Calgary","starts_at":"2023-11-12T12:00:00Z","local_date":"2023-11-12","artist_name":"Probe Kiss"},
    {"source":"setlistfm","source_id":"same-probe-2","name":"Probe Kiss","venue_name":"Probe Dome","venue_city":"Calgary","starts_at":"2023-11-12T12:00:00Z","local_date":"2023-11-12","artist_name":"Probe Kiss"},
    {"source":"setlistfm","source_id":"same-probe-3","name":"Probe Kiss","venue_name":"Probe Club","venue_city":"Calgary","starts_at":"2023-11-12T12:00:00Z","local_date":"2023-11-12","artist_name":"Probe Kiss"},
    {"source":"ticketmaster","source_id":"same-probe-4","name":"Probe Jazz","venue_name":"Probe Blue Note","venue_city":"New York","starts_at":"2027-01-06T01:00:00Z","local_date":"2027-01-05","artist_name":"Probe Jazz"},
    {"source":"ticketmaster","source_id":"same-probe-5","name":"Probe Jazz","venue_name":"Probe Blue Note","venue_city":"New York","starts_at":"2027-01-06T03:30:00Z","local_date":"2027-01-05","artist_name":"Probe Jazz"}
  ]'::jsonb);
  if (v_result ->> 'inserted')::int <> 4 or (v_result ->> 'merged')::int <> 1 then
    raise exception 'same show: expected 4 inserted + 1 merged, got %', v_result;
  end if;
  select count(*) into v_count from public.events where source_id like 'same-probe-%';
  if v_count <> 4 then raise exception 'same show: % rows stored (expected 4)', v_count; end if;
  if exists (select 1 from public.events where source_id = 'same-probe-2') then
    raise exception 'same show: the duplicate setlist was stored';
  end if;
  if has_function_privilege('anon', 'public.handle_new_user()', 'execute')
     or has_function_privilege('authenticated', 'public.handle_new_user()', 'execute') then
    raise exception 'handle_new_user is still an RPC endpoint';
  end if;
  delete from public.events where source_id like 'same-probe-%';
exception when others then
  delete from public.events where source_id like 'same-probe-%';
  raise;
end
$$ language plpgsql;

-- Explore data (20261201120000_explore_data.sql): PostGIS location, new event columns, ingest merge
-- rules, event_rsvps RLS, explore_events and the export. Same sentinel pattern as DF-2a: the inner
-- block ends by raising WBPRB and catches only that, so every insert rolls back. Any other error
-- fails CI. Probe events sit at lng 20 / lat -40 (open sea), clear of the Edmonton seed rows.
-- a follows b and d; c is a stranger; d blocks a (the block drops the follows) and a's follow of d
-- is then re-inserted as postgres, so only the policy can hide d.
do $$
declare
  v_a  uuid := 'a4000000-0000-4000-8000-00000000000a';
  v_b  uuid := 'b4000000-0000-4000-8000-00000000000b';
  v_c  uuid := 'c4000000-0000-4000-8000-00000000000c';
  v_d  uuid := 'd4000000-0000-4000-8000-00000000000d';
  v_e1 uuid;
  v_e2 uuid;
  v_e3 uuid;
  v_e4 uuid;
  v_e5 uuid;
  v_e6 uuid;
  v_e7 uuid;
  v_count   int;
  v_n1      int;
  v_n2      int;
  v_n3      int;
  v_n4      int;
  v_n5      int;
  v_n6      int;
  v_n7      int;
  v_n8      int;
  v_text    text;
  v_names   text[];
  v_ok1     bool;
  v_ok2     bool;
  v_ok3     bool;
  v_row     record;
  v_result  jsonb;
  v_export  jsonb;
  v_fn      text := 'public.explore_events(double precision,double precision,double precision,double precision,text[],timestamptz,timestamptz,text,text,double precision,double precision,int,boolean)';
begin
  begin
    -- 0. catalog: extension, columns, generated location, index, constraints, RLS, grants, seed.
    if not exists (select 1 from pg_extension e join pg_namespace n on n.oid = e.extnamespace
                   where e.extname = 'postgis' and n.nspname = 'extensions') then
      raise exception 'postgis is not installed in schema extensions (explore data)';
    end if;
    select count(*) into v_count from information_schema.columns
      where table_schema = 'public' and table_name = 'events' and is_nullable = 'YES'
        and column_name in ('category', 'ends_at', 'doors_at', 'price_min_cents', 'price_currency',
                            'image_url', 'thumb_url', 'location');
    if v_count <> 8 then raise exception 'events: % of the 8 Explore columns found (explore data)', v_count; end if;
    select count(*) into v_count from information_schema.columns
      where table_schema = 'public' and table_name = 'events' and column_name = 'location'
        and is_generated = 'ALWAYS';
    if v_count <> 1 then raise exception 'events.location is not a generated column (explore data)'; end if;
    select count(*) into v_count from pg_indexes
      where schemaname = 'public' and indexname = 'events_location_gist' and indexdef like '%gist%';
    if v_count <> 1 then raise exception 'events_location_gist missing (explore data)'; end if;
    select count(*) into v_count from pg_constraint
      where conrelid = 'public.events'::regclass and contype = 'c'
        and conname in ('events_category_check', 'events_ends_at_check', 'events_price_min_cents_check',
                        'events_price_currency_check', 'events_price_pair_check',
                        'events_image_url_check', 'events_thumb_url_check');
    if v_count <> 7 then raise exception 'events: % of the 7 Explore checks found (explore data)', v_count; end if;
    select count(*) into v_count from pg_class where oid = 'public.event_rsvps'::regclass and relrowsecurity;
    if v_count <> 1 then raise exception 'event_rsvps has no RLS (explore data)'; end if;
    select string_agg(policyname || ':' || cmd, ',' order by policyname) into v_text
      from pg_policies where schemaname = 'public' and tablename = 'event_rsvps';
    if v_text is distinct from
       'event_rsvps delete self:DELETE,event_rsvps insert self:INSERT,event_rsvps select visible:SELECT,event_rsvps update self:UPDATE' then
      raise exception 'event_rsvps policies are not the 4 named ones: % (explore data)', v_text;
    end if;
    if has_table_privilege('anon', 'public.event_rsvps', 'select') then
      raise exception 'anon can read event_rsvps (explore data)';
    end if;
    if has_function_privilege('anon', v_fn, 'execute') or not has_function_privilege('authenticated', v_fn, 'execute') then
      raise exception 'explore_events grants are wrong (explore data)';
    end if;
    if exists (select 1 from pg_proc where oid = v_fn::regprocedure and prosecdef) then
      raise exception 'explore_events must be SECURITY INVOKER (explore data)';
    end if;
    if not exists (select 1 from pg_proc where oid = v_fn::regprocedure
                   and proconfig @> array['search_path=""']) then
      raise exception 'explore_events must set search_path = empty (explore data)';
    end if;
    select count(*) into v_count from public.events
      where source = 'seed' and source_id like 'seed-explore-%' and starts_at > now() and location is not null;
    if v_count <> 8 then raise exception '% of the 8 seed-explore rows are upcoming and located (explore data)', v_count; end if;

    -- 1. seed: users, follows, block, events, rsvps, a save.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-ex-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-ex-b@example.invalid'),
             (v_c, 'authenticated', 'authenticated', 'rls-probe-ex-c@example.invalid'),
             (v_d, 'authenticated', 'authenticated', 'rls-probe-ex-d@example.invalid');
    insert into public.follows (follower_id, followee_id) values (v_a, v_b), (v_a, v_d);
    insert into public.blocks (blocker_id, blocked_id) values (v_d, v_a);
    insert into public.follows (follower_id, followee_id) values (v_a, v_d);

    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng,
                               category, price_min_cents, price_currency, source_url)
      values ('Probe Explore One', 'Probe Hall', 'Probe Bay', now() + interval '2 days', 'probe-ex', 'probe-ex-1',
              -40.00, 20.00, 'club', 2500, 'CAD', 'https://example.com/one')
      returning id into v_e1;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Explore Two', 'Probe Hall', 'Probe Bay', now() + interval '5 days', 'probe-ex', 'probe-ex-2',
              -40.01, 20.01, 'Probe Artist Zed')
      returning id into v_e2;
    insert into public.events (name, venue_name, venue_city, starts_at, ends_at, source, source_id, venue_lat, venue_lng, category)
      values ('Probe Explore Fest', 'Probe Park', 'Probe Bay', now() + interval '1 day', now() + interval '4 days',
              'probe-ex', 'probe-ex-3', -40.02, 20.02, 'festival')
      returning id into v_e3;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Explore Past', 'Probe Hall', 'Probe Bay', now() - interval '3 days', 'probe-ex', 'probe-ex-4',
              -40.03, 20.03)
      returning id into v_e4;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Explore Far', 'Probe Hall', 'Probe Far', now() + interval '2 days', 'probe-ex', 'probe-ex-5',
              -30.00, 30.00)
      returning id into v_e5;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Explore Now', 'Probe Hall', 'Probe Bay', now() - interval '1 hour', 'probe-ex', 'probe-ex-6',
              -40.09, 20.00)
      returning id into v_e6;
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('Probe Explore NoGeo', 'Probe Hall', now() + interval '2 days', 'probe-ex', 'probe-ex-7')
      returning id into v_e7;

    insert into public.event_rsvps (user_id, event_id, status, created_at) values
      (v_b, v_e1, 'going', now() - interval '1 hour'),
      (v_c, v_e1, 'going', now()),
      (v_d, v_e1, 'going', now()),
      (v_a, v_e1, 'interested', now()),
      (v_b, v_e2, 'interested', now());
    insert into public.saved_events (user_id, event_id) values (v_a, v_e3);

    -- 2. location follows venue_lat / venue_lng and can't be written.
    select count(*) into v_count from public.events
      where id in (v_e1, v_e2, v_e3, v_e4, v_e5, v_e6) and location is not null;
    if v_count <> 6 then raise exception 'location null for an event with coordinates (explore data)'; end if;
    if (select location from public.events where id = v_e7) is not null then
      raise exception 'location set for an event without coordinates (explore data)';
    end if;
    update public.events set venue_lat = -41.0 where id = v_e5;
    if (select round(extensions.st_y(location::extensions.geometry)::numeric, 3) from public.events where id = v_e5) <> -41.000 then
      raise exception 'location did not follow venue_lat (explore data)';
    end if;
    v_ok1 := false;
    begin
      update public.events set location = null where id = v_e5;
    exception when sqlstate '428C9' then
      v_ok1 := true;
    end;
    if not v_ok1 then raise exception 'events.location accepted a write (explore data)'; end if;
    update public.events set venue_lat = -30.0 where id = v_e5;

    -- 3. as a: rsvp policies.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    insert into public.event_rsvps (user_id, event_id, status) values (v_a, v_e3, 'going');
    update public.event_rsvps set status = 'interested' where user_id = v_a and event_id = v_e3;
    get diagnostics v_n1 = row_count;
    delete from public.event_rsvps where user_id = v_a and event_id = v_e3;
    get diagnostics v_n2 = row_count;
    v_ok1 := false;
    begin
      insert into public.event_rsvps (user_id, event_id, status) values (v_b, v_e3, 'going');
    exception when insufficient_privilege then
      v_ok1 := true;
    end;
    update public.event_rsvps set status = 'going' where user_id = v_b and event_id = v_e2;
    get diagnostics v_n3 = row_count;
    v_ok2 := false;
    begin
      insert into public.event_rsvps (user_id, event_id, status) values (v_a, v_e2, 'maybe');
    exception when check_violation then
      v_ok2 := true;
    end;
    select count(*) filter (where user_id in (v_a, v_b)), count(*) filter (where user_id in (v_c, v_d))
      into v_n4, v_n5
      from public.event_rsvps where event_id in (v_e1, v_e2);
    reset role;
    if v_n1 <> 1 then raise exception 'event_rsvps: a could not update their own rsvp (explore data)'; end if;
    if v_n2 <> 1 then raise exception 'event_rsvps: a could not delete their own rsvp (explore data)'; end if;
    if not v_ok1 then raise exception 'event_rsvps: a inserted a row for b (explore data)'; end if;
    if v_n3 <> 0 then raise exception 'event_rsvps: a updated b''s row (explore data)'; end if;
    if not v_ok2 then raise exception 'event_rsvps: an invalid status was accepted (explore data)'; end if;
    if v_n4 <> 3 or v_n5 <> 0 then
      raise exception 'event_rsvps: a sees % own/friend rows (expected 3) and % stranger/blocked rows (expected 0) (explore data)', v_n4, v_n5;
    end if;

    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    begin
      select count(*) into v_n1 from public.event_rsvps;
    exception when insufficient_privilege then
      v_n1 := 0;
    end;
    v_ok1 := false;
    begin
      perform 1 from public.explore_events(19.9, -40.1, 20.1, -39.9);
    exception when insufficient_privilege then
      v_ok1 := true;
    end;
    reset role;
    if v_n1 <> 0 then raise exception 'anon sees event_rsvps (explore data)'; end if;
    if not v_ok1 then raise exception 'anon can run explore_events (explore data)'; end if;

    -- 4. as a: explore_events.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    -- box: e1, e2, e3 and e6 (started an hour ago, no end: still within 4 hours); not the past or far events
    select count(*), count(*) filter (where name in ('Probe Explore Past', 'Probe Explore Far', 'Probe Explore NoGeo'))
      into v_n1, v_n2 from public.explore_events(19.9, -40.1, 20.1, -39.9);
    -- categories (null category counts as concert), dates (overlap semantics), text. A to_ts-only window
    -- also counts past events in it (#173: the past probe, 3 days ago, is in the box).
    select count(*) into v_n3 from public.explore_events(19.9, -40.1, 20.1, -39.9, categories => array['festival']);
    select count(*) into v_n4 from public.explore_events(19.9, -40.1, 20.1, -39.9, categories => array['concert']);
    select count(*) into v_n5 from public.explore_events(19.9, -40.1, 20.1, -39.9, categories => array['club', 'festival']);
    select count(*) into v_n6 from public.explore_events(19.9, -40.1, 20.1, -39.9, from_ts => now() + interval '3 days');
    select count(*) into v_n7 from public.explore_events(19.9, -40.1, 20.1, -39.9, to_ts => now() + interval '36 hours');
    select count(*) into v_n8 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => '  explore two ');
    select count(*) into v_count from public.explore_events(19.9, -40.1, 20.1, -39.9, q => 'club');
    if v_n1 <> 4 or v_n2 <> 0 then
      reset role;
      raise exception 'explore_events: % rows in the box (expected 4), % unwanted (explore data)', v_n1, v_n2;
    end if;
    if (v_n3, v_n4, v_n5) is distinct from (1, 2, 2) then
      reset role;
      raise exception 'explore_events: category filter gave %, %, % (expected 1, 2, 2) (explore data)', v_n3, v_n4, v_n5;
    end if;
    if (v_n6, v_n7, v_n8, v_count) is distinct from (2, 3, 1, 1) then
      reset role;
      raise exception 'explore_events: from/to/q gave %, %, %, % (expected 2, 3, 1, 1) (explore data)', v_n6, v_n7, v_n8, v_count;
    end if;
    select count(*) into v_n1 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => '%');
    if v_n1 <> 0 then reset role; raise exception 'explore_events: a LIKE wildcard matched (explore data)'; end if;
    -- #168: the map search matches name, venue and artist, case-insensitively; "_" is literal; "" is no filter.
    select count(*) into v_n1 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => 'PROBE EXPLORE FEST');
    select count(*) into v_n2 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => 'probe park');
    select count(*) into v_n3 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => 'artist zed');
    select count(*) into v_n4 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => 'Probe_Explore');
    select count(*) into v_n5 from public.explore_events(19.9, -40.1, 20.1, -39.9, q => '');
    if (v_n1, v_n2, v_n3, v_n4, v_n5) is distinct from (1, 1, 1, 0, 4) then
      reset role;
      raise exception 'explore_events: q name/venue/artist/underscore/empty gave %, %, %, %, % (expected 1, 1, 1, 0, 4) (explore data)',
        v_n1, v_n2, v_n3, v_n4, v_n5;
    end if;

    -- #184: free_only keeps only price_min_cents = 0 (a null price is not free). Probe two becomes free.
    reset role;
    update public.events set price_min_cents = 0, price_currency = 'CAD' where id = v_e2;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    select count(*), count(*) filter (where id = v_e2 and price_min_cents = 0)
      into v_n1, v_n2 from public.explore_events(19.9, -40.1, 20.1, -39.9, free_only => true);
    select count(*) into v_n3 from public.explore_events(19.9, -40.1, 20.1, -39.9, free_only => false);
    if (v_n1, v_n2, v_n3) is distinct from (1, 1, 4) then
      reset role;
      raise exception 'explore_events: free_only gave %, %, % (expected 1, 1, 4) (explore data)', v_n1, v_n2, v_n3;
    end if;

    -- friends, counts, my_status, saved
    select * into v_row from public.explore_events(19.9, -40.1, 20.1, -39.9) where name = 'Probe Explore One';
    if jsonb_array_length(v_row.friends_going) <> 1 or (v_row.friends_going -> 0 ->> 'id') <> v_b::text
       or v_row.friends_going_count <> 1 or v_row.friends_interested_count <> 0
       or v_row.my_status is distinct from 'interested' or v_row.saved
       or v_row.category <> 'club' or v_row.price_min_cents <> 2500 or v_row.price_currency <> 'CAD'
       or v_row.ticket_url is not null then
      reset role;
      raise exception 'explore_events: friends/counts/status wrong for event one: % (explore data)', to_jsonb(v_row);
    end if;
    select * into v_row from public.explore_events(19.9, -40.1, 20.1, -39.9) where name = 'Probe Explore Two';
    if v_row.friends_going <> '[]'::jsonb or v_row.friends_going_count <> 0 or v_row.friends_interested_count <> 1
       or v_row.my_status is not null or v_row.category <> 'concert' then
      reset role;
      raise exception 'explore_events: friends/counts wrong for event two: % (explore data)', to_jsonb(v_row);
    end if;
    select * into v_row from public.explore_events(19.9, -40.1, 20.1, -39.9) where name = 'Probe Explore Fest';
    if not v_row.saved or v_row.category <> 'festival' then
      reset role;
      raise exception 'explore_events: saved flag wrong for the festival: % (explore data)', to_jsonb(v_row);
    end if;

    -- distance, sort, limit
    select count(*) into v_n1 from public.explore_events(19.9, -40.1, 20.1, -39.9) where distance_m is not null;
    select count(*) into v_n2 from public.explore_events(19.9, -40.1, 20.1, -39.9, user_lng => 20.0, user_lat => -40.1)
      where distance_m > 0;
    select array_agg(name) into v_names
      from (select name from public.explore_events(19.9, -40.1, 20.1, -39.9, sort => 'closest', user_lng => 20.0, user_lat => -40.1)) t;
    select name into v_text
      from public.explore_events(19.9, -40.1, 20.1, -39.9, sort => 'friends') limit 1;
    select count(*) into v_n3 from public.explore_events(19.9, -40.1, 20.1, -39.9, lim => 2);
    -- the Edmonton seed rows show up in an Edmonton box
    select count(*) into v_n4 from public.explore_events(-113.7, 53.4, -113.3, 53.7)
      where name in ('Night Fever', 'Juniper Static', 'Winter Light Fest', 'Glass Coast', 'Field Notes',
                     'Afterglow', 'Folk Fest Social', 'Oilers vs Flames');
    -- export: only a's rsvp
    v_export := public.export_my_data() -> 'event_rsvps';
    reset role;
    if v_n1 <> 0 then raise exception 'explore_events: distance_m set without a user point (explore data)'; end if;
    if v_n2 <> 4 then raise exception 'explore_events: % positive distances (expected 4) (explore data)', v_n2; end if;
    if v_names is distinct from array['Probe Explore Now', 'Probe Explore Fest', 'Probe Explore Two', 'Probe Explore One'] then
      raise exception 'explore_events: closest order was % (explore data)', v_names;
    end if;
    if v_text <> 'Probe Explore One' then raise exception 'explore_events: friends sort started with % (explore data)', v_text; end if;
    if v_n3 <> 2 then raise exception 'explore_events: lim => 2 returned % rows (explore data)', v_n3; end if;
    if v_n4 <> 8 then raise exception 'explore_events: % of the 8 Edmonton seed events in the Edmonton box (explore data)', v_n4; end if;
    if jsonb_array_length(v_export) <> 1 or (v_export -> 0 ->> 'status') <> 'interested'
       or (v_export -> 0 ->> 'event') <> 'Probe Explore One' then
      raise exception 'export_my_data: event_rsvps for a was % (explore data)', v_export;
    end if;

    -- 5. ingest_events: same-source refresh keeps old values, merges are first non-null wins.
    v_result := public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-1","name":"Probe Ingest","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-02T02:00:00Z","local_date":"2027-03-01","artist_name":"Probe Ingest","category":"club","image_url":"https://img.example/a.jpg","thumb_url":"https://img.example/a-small.jpg","price_min_cents":3000,"price_currency":"CAD","ends_at":"2027-03-02T05:00:00Z"}
    ]'::jsonb);
    if (v_result ->> 'inserted')::int <> 1 then raise exception 'ingest: first row not inserted: % (explore data)', v_result; end if;

    -- refresh with nothing new: everything stays
    perform public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-1","name":"Probe Ingest","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-02T02:00:00Z","local_date":"2027-03-01","artist_name":"Probe Ingest"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-1';
    if v_row.image_url <> 'https://img.example/a.jpg' or v_row.thumb_url <> 'https://img.example/a-small.jpg'
       or v_row.category <> 'club' or v_row.price_min_cents <> 3000 or v_row.price_currency <> 'CAD'
       or v_row.ends_at <> '2027-03-02T05:00:00Z' then
      raise exception 'ingest: a null refresh overwrote stored values: % (explore data)', to_jsonb(v_row);
    end if;

    -- price and currency move as a pair
    perform public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-1","name":"Probe Ingest","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-02T02:00:00Z","price_min_cents":4500,"price_currency":"USD"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-1';
    if v_row.price_min_cents <> 4500 or v_row.price_currency <> 'USD' then
      raise exception 'ingest: price and currency did not move together: % (explore data)', to_jsonb(v_row);
    end if;

    -- bad values are dropped one by one and the row is still refreshed (not skipped)
    v_result := public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-1","name":"Probe Ingest Renamed","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-02T02:00:00Z","category":"opera","image_url":"http://insecure.example/x.jpg","thumb_url":"not a url","price_min_cents":5000,"price_currency":"cad","ends_at":"2027-03-01T00:00:00Z"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-1';
    if (v_result ->> 'updated')::int <> 1 or (v_result ->> 'skipped')::int <> 0 or v_row.name <> 'Probe Ingest Renamed' then
      raise exception 'ingest: a row with bad Explore values was skipped: % (explore data)', v_result;
    end if;
    if v_row.category <> 'club' or v_row.image_url <> 'https://img.example/a.jpg'
       or v_row.price_min_cents <> 4500 or v_row.price_currency <> 'USD'
       or v_row.ends_at <> '2027-03-02T05:00:00Z' then
      raise exception 'ingest: bad values replaced good ones: % (explore data)', to_jsonb(v_row);
    end if;

    -- a start moved past the stored end drops that end instead of failing the check
    v_result := public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-1","name":"Probe Ingest","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-03T02:00:00Z"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-1';
    if (v_result ->> 'updated')::int <> 1 or v_row.ends_at is not null then
      raise exception 'ingest: a stale ends_at survived a later start: % (explore data)', to_jsonb(v_row);
    end if;

    -- cross-source merge: the first non-null value stays
    v_result := public.ingest_events('[
      {"source":"seatgeek","source_id":"probe-ing-2","name":"Probe Ingest","venue_name":"Ingest Hall","venue_city":"Ingestville","starts_at":"2027-03-03T02:00:00Z","local_date":"2027-03-01","artist_name":"Probe Ingest","category":"festival","image_url":"https://img.example/sg.jpg","price_min_cents":100,"price_currency":"USD"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-1';
    if (v_result ->> 'merged')::int <> 1 or v_row.category <> 'club' or v_row.image_url <> 'https://img.example/a.jpg'
       or v_row.price_min_cents <> 4500 or v_row.price_currency <> 'USD' then
      raise exception 'ingest: a merge replaced the first values: % / % (explore data)', v_result, to_jsonb(v_row);
    end if;

    -- cross-source merge: fills what the first row lacked, price and currency together
    perform public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-3","name":"Probe Fill","venue_name":"Fill Hall","venue_city":"Fillton","starts_at":"2027-04-02T02:00:00Z","local_date":"2027-04-01","artist_name":"Probe Fill"}
    ]'::jsonb);
    v_result := public.ingest_events('[
      {"source":"seatgeek","source_id":"probe-ing-4","name":"Probe Fill","venue_name":"Fill Hall","venue_city":"Fillton","starts_at":"2027-04-02T02:00:00Z","local_date":"2027-04-01","artist_name":"Probe Fill","category":"concert","image_url":"https://img.example/fill.jpg","thumb_url":"https://img.example/fill-s.jpg","price_min_cents":2000,"price_currency":"USD","ends_at":"2027-04-02T05:00:00Z"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-3';
    if (v_result ->> 'merged')::int <> 1 or v_row.category <> 'concert' or v_row.image_url <> 'https://img.example/fill.jpg'
       or v_row.thumb_url <> 'https://img.example/fill-s.jpg'
       or v_row.price_min_cents <> 2000 or v_row.price_currency <> 'USD'
       or v_row.ends_at <> '2027-04-02T05:00:00Z' then
      raise exception 'ingest: a merge did not fill the empty fields: % / % (explore data)', v_result, to_jsonb(v_row);
    end if;

    -- a brand-new row with bad values is inserted with those fields null
    v_result := public.ingest_events('[
      {"source":"ticketmaster","source_id":"probe-ing-5","name":"Probe Bad","venue_name":"Bad Hall","starts_at":"2027-05-02T02:00:00Z","category":"opera","image_url":"http://x.example/i.jpg","price_min_cents":5,"price_currency":"XX","ends_at":"2027-05-01T00:00:00Z"}
    ]'::jsonb);
    select * into v_row from public.events where source_id = 'probe-ing-5';
    if (v_result ->> 'inserted')::int <> 1 or v_row.category is not null or v_row.image_url is not null
       or v_row.price_min_cents is not null or v_row.price_currency is not null or v_row.ends_at is not null then
      raise exception 'ingest: bad values on a new row: % / % (explore data)', v_result, to_jsonb(v_row);
    end if;

    raise exception 'explore data probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- Explore search and past events (20261202120000_explore_search.sql, issues #171 and #173): explore_search is
-- SECURITY INVOKER, executable by authenticated only, matches like explore_events, ranks by
-- distance, and returns the same row as explore_events. Same sentinel pattern as the block above:
-- the inner block ends by raising WBPRB, so every insert rolls back. Probe events sit at open sea
-- (lng 20..30 / lat -40..-30) and every assertion filters on 'Probe Anywhere%' names, so the seed
-- rows can't interfere. a follows b.
do $$
declare
  v_a  uuid := 'a5000000-0000-4000-8000-00000000000a';
  v_b  uuid := 'b5000000-0000-4000-8000-00000000000b';
  v_e1 uuid;
  v_e3 uuid;
  v_n1      int;
  v_n2      int;
  v_n3      int;
  v_n4      int;
  v_n5      int;
  v_n6      int;
  v_names   text[];
  v_text    text;
  v_ok1     bool;
  v_json1   jsonb;
  v_json2   jsonb;
  v_fn      text := 'public.explore_search(text,text[],timestamptz,timestamptz,double precision,double precision,int)';
begin
  begin
    -- 1. catalog: SECURITY INVOKER, empty search_path, grants.
    if exists (select 1 from pg_proc where oid = v_fn::regprocedure and prosecdef) then
      raise exception 'explore_search must be SECURITY INVOKER (explore search)';
    end if;
    if not exists (select 1 from pg_proc where oid = v_fn::regprocedure
                   and proconfig @> array['search_path=""']) then
      raise exception 'explore_search must set search_path = empty (explore search)';
    end if;
    if has_function_privilege('anon', v_fn, 'execute') or not has_function_privilege('authenticated', v_fn, 'execute') then
      raise exception 'explore_search grants are wrong (explore search)';
    end if;
    -- search_events (Feed search) must still resolve with one argument: no overload ambiguity.
    if (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'search_events') <> 1 then
      raise exception 'search_events has more than one overload (explore search)';
    end if;

    -- 2. seed.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-as-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-as-b@example.invalid');
    insert into public.follows (follower_id, followee_id) values (v_a, v_b);

    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng,
                               category, artist_name, price_min_cents, price_currency, source_url)
      values ('Probe Anywhere Near', 'Zebra Arena', 'Probe Bay', now() + interval '2 days', 'probe-as', 'probe-as-1',
              -40.00, 20.00, 'club', 'Probe Anywhere Artist', 2500, 'CAD', 'https://example.com/near')
      returning id into v_e1;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Anywhere Far', 'Hall Q', 'Probe Far', now() + interval '3 days', 'probe-as', 'probe-as-2',
              -30.00, 30.00);
    insert into public.events (name, venue_name, venue_city, starts_at, ends_at, source, source_id, venue_lat, venue_lng, category)
      values ('Probe Anywhere Fest', 'Hall Q', 'Probe Bay', now() + interval '1 day', now() + interval '4 days',
              'probe-as', 'probe-as-3', -40.00, 21.00, 'festival')
      returning id into v_e3;
    insert into public.events (name, venue_name, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Anywhere Past', 'Hall Q', now() - interval '3 days', 'probe-as', 'probe-as-4', -40.03, 20.03);
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('Probe Anywhere NoGeo', 'Hall Q', now() + interval '2 days', 'probe-as', 'probe-as-5');
    insert into public.events (name, venue_name, starts_at, source, source_id, venue_lat, venue_lng)
      values ('Probe Anywhere Now', 'Hall Q', now() - interval '1 hour', 'probe-as', 'probe-as-6', -40.09, 20.00);

    insert into public.event_rsvps (user_id, event_id, status, created_at) values
      (v_b, v_e1, 'going', now() - interval '1 hour'),
      (v_a, v_e1, 'interested', now());
    insert into public.saved_events (user_id, event_id) values (v_a, v_e1);

    -- 3. as anon: no access.
    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    v_ok1 := false;
    begin
      perform 1 from public.explore_search('probe anywhere');
    exception when insufficient_privilege then
      v_ok1 := true;
    end;
    reset role;
    if not v_ok1 then raise exception 'anon can run explore_search (explore search)'; end if;

    -- 4. as a: ranking, filters, matching, limit.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);

    -- near (20, -40): upcoming nearest first (Near, Now, Fest, Far), then the past one; no coordinates: excluded
    select array_agg(name order by ord) into v_names
      from (select name, row_number() over () as ord
            from public.explore_search('probe anywhere', near_lng => 20, near_lat => -40) where name like 'Probe Anywhere%') t;
    if v_names is distinct from array['Probe Anywhere Near', 'Probe Anywhere Now', 'Probe Anywhere Fest', 'Probe Anywhere Far', 'Probe Anywhere Past'] then
      reset role;
      raise exception 'explore_search: distance order was % (explore search)', v_names;
    end if;
    -- no point: soonest start first, and no distance
    select array_agg(name order by ord) into v_names
      from (select name, row_number() over () as ord from public.explore_search('probe anywhere')) t;
    select count(*) into v_n1 from public.explore_search('probe anywhere') where distance_m is not null;
    select count(*) into v_n2
      from public.explore_search('probe anywhere', near_lng => 20, near_lat => -40) where distance_m is null;
    reset role;
    if v_names is distinct from array['Probe Anywhere Now', 'Probe Anywhere Fest', 'Probe Anywhere Near', 'Probe Anywhere Far', 'Probe Anywhere Past'] then
      raise exception 'explore_search: start order without a point was % (explore search)', v_names;
    end if;
    if v_n1 <> 0 or v_n2 <> 0 then
      raise exception 'explore_search: distance_m wrong without / with a point (% / %) (explore search)', v_n1, v_n2;
    end if;

    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    -- near (30, -30): Far first
    select name into v_text
      from public.explore_search('probe anywhere', near_lng => 30, near_lat => -30) limit 1;
    -- blank, wildcard and literal-underscore terms; case-insensitive; trimmed
    select count(*) into v_n1 from public.explore_search('');
    select count(*) into v_n2 from public.explore_search('   ');
    select count(*) into v_n3 from public.explore_search(null);
    select count(*) into v_n4 from public.explore_search('%');
    select count(*) into v_n5 from public.explore_search('Probe_Anywhere');
    select count(*) into v_n6 from public.explore_search('  PROBE ANYWHERE NEAR ');
    if (v_n1, v_n2, v_n3, v_n4, v_n5, v_n6) is distinct from (0, 0, 0, 0, 0, 1) then
      reset role;
      raise exception 'explore_search: blank/wildcard/underscore/case gave %, %, %, %, %, % (expected 0, 0, 0, 0, 0, 1) (explore search)',
        v_n1, v_n2, v_n3, v_n4, v_n5, v_n6;
    end if;
    if v_text is distinct from 'Probe Anywhere Far' then
      reset role;
      raise exception 'explore_search: nearest to (30, -30) was % (explore search)', v_text;
    end if;
    -- venue and artist matches; a category prefix alone does not match (every arm must be trigram-indexable)
    select count(*) into v_n1 from public.explore_search('zebra arena');
    select count(*) into v_n2 from public.explore_search('anywhere artist');
    select count(*) into v_n3 from public.explore_search('festiv') where name like 'Probe Anywhere%';
    if (v_n1, v_n2, v_n3) is distinct from (1, 1, 0) then
      reset role;
      raise exception 'explore_search: venue/artist/category-only gave %, %, % (expected 1, 1, 0) (explore search)', v_n1, v_n2, v_n3;
    end if;
    -- categories and the date window behave like explore_events
    select count(*) into v_n1 from public.explore_search('probe anywhere', categories => array['festival']);
    select count(*) into v_n2 from public.explore_search('probe anywhere', categories => array['concert']);
    select count(*) into v_n3 from public.explore_search('probe anywhere', categories => array['club', 'festival']);
    select count(*) into v_n4 from public.explore_search('probe anywhere', from_ts => now() + interval '3 days');
    select count(*) into v_n5 from public.explore_search('probe anywhere', to_ts => now() + interval '36 hours');
    if (v_n1, v_n2, v_n3, v_n4, v_n5) is distinct from (1, 3, 2, 2, 3) then
      reset role;
      raise exception 'explore_search: category/date filters gave %, %, %, %, % (expected 1, 3, 2, 2, 3) (explore search)',
        v_n1, v_n2, v_n3, v_n4, v_n5;
    end if;
    -- #173: a window in the past finds only the past event; explore_events honours it, and without a
    -- window it stays upcoming-only
    select count(*), min(name) into v_n1, v_text
      from public.explore_search('probe anywhere', from_ts => now() - interval '5 days', to_ts => now() - interval '2 days');
    select count(*) into v_n2 from public.explore_events(19.9, -40.1, 20.1, -39.9,
      from_ts => now() - interval '5 days', to_ts => now() - interval '2 days') where name = 'Probe Anywhere Past';
    select count(*) into v_n3 from public.explore_events(19.9, -40.1, 20.1, -39.9) where name = 'Probe Anywhere Past';
    select count(*) into v_n4 from public.explore_events(19.9, -40.1, 20.1, -39.9,
      from_ts => now() - interval '5 days', to_ts => now() - interval '2 days') where name <> 'Probe Anywhere Past' and name like 'Probe Anywhere%';
    if (v_n1, v_n2, v_n3, v_n4) is distinct from (1, 1, 0, 0) or v_text is distinct from 'Probe Anywhere Past' then
      reset role;
      raise exception 'explore past window gave %, %, %, % / % (expected 1, 1, 0, 0 / Probe Anywhere Past) (explore search)',
        v_n1, v_n2, v_n3, v_n4, v_text;
    end if;
    -- limit: 1 stays 1, 0 is clamped to 1, a huge value is capped at 20
    select count(*) into v_n1 from public.explore_search('probe anywhere', lim => 1);
    select count(*) into v_n2 from public.explore_search('probe anywhere', lim => 0);
    select count(*) into v_n3 from public.explore_search('probe anywhere', lim => 1000);
    if (v_n1, v_n2) is distinct from (1, 1) or v_n3 not between 1 and 20 then
      reset role;
      raise exception 'explore_search: lim gave %, %, % (expected 1, 1, <= 20) (explore search)', v_n1, v_n2, v_n3;
    end if;

    -- 5. parity: the same event comes back with the same row from explore_events (distance aside). Matched by
    -- name; explore_events also matches a category prefix, explore_search does not.
    select to_jsonb(t) - 'distance_m' into v_json1
      from public.explore_search('probe anywhere near') t;
    select to_jsonb(t) - 'distance_m' into v_json2
      from public.explore_events(19.9, -40.1, 20.1, -39.9) t where t.name = 'Probe Anywhere Near';
    reset role;
    if v_json1 is distinct from v_json2 or v_json1 is null then
      raise exception 'explore_search row differs from explore_events: % vs % (explore search)', v_json1, v_json2;
    end if;
    if jsonb_array_length(v_json1 -> 'friends_going') <> 1 or (v_json1 ->> 'my_status') <> 'interested'
       or not (v_json1 ->> 'saved')::boolean then
      raise exception 'explore_search: friends/status/saved wrong: % (explore search)', v_json1;
    end if;

    raise exception 'explore search probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- F-SEARCH slice 1 (20261203120000_artists.sql, 20261203120100_search_rpcs.sql, issue #177): the artists table, the
-- triggers that add new artists, and search_suggest / suggested_artists / artist_shows / follow_artist /
-- search_anchor. Same sentinel pattern as the blocks above: the inner block ends by raising WBPRB, so every
-- insert rolls back. Probe events sit at open sea (lng 40..44 / lat -46..-42) and every assertion filters on
-- 'Probe Zq%' artist names. a follows b, d, e and f; c is a stranger; d blocks a (a's follow of d is inserted
-- after the block, so only the policies can hide d). a's profile city is 'Probe Zq City'.
do $$
declare
  v_a uuid := 'a6000000-0000-4000-8000-00000000000a';
  v_b uuid := 'b6000000-0000-4000-8000-00000000000b';
  v_c uuid := 'c6000000-0000-4000-8000-00000000000c';
  v_d uuid := 'd6000000-0000-4000-8000-00000000000d';
  v_e uuid := 'e6000000-0000-4000-8000-00000000000e';
  v_f uuid := 'f6000000-0000-4000-8000-00000000000f';
  v_t1 timestamptz := date_trunc('day', now()) - interval '10 days' + interval '20 hours';
  v_t4 timestamptz := date_trunc('day', now()) - interval '400 days' + interval '20 hours';
  v_t5 timestamptz := date_trunc('day', now()) + interval '5 days' + interval '20 hours';
  v_t6 timestamptz := date_trunc('day', now()) + interval '20 days' + interval '20 hours';
  v_c1 uuid; v_c2 uuid; v_c3 uuid; v_c4 uuid; v_c5 uuid; v_c6 uuid;
  v_ev uuid;
  v_art uuid;
  v_foll uuid;
  v_n int; v_n2 int; v_n3 int; v_n4 int;
  v_ok bool;
  v_text text;
  v_texts text[];
  v_days date[];
  v_row record;
  v_fn text;
  v_fns text[] := array[
    'public.search_anchor(double precision,double precision)',
    'public.search_suggest(text,int,text[],double precision,double precision)',
    'public.suggested_artists(int,double precision,double precision)',
    'public.artist_shows(uuid,int,text,boolean,text,double precision,double precision)',
    'public.follow_artist(uuid,boolean)'];
begin
  begin
    -- 1. catalog.
    if not (select relrowsecurity from pg_class where oid = 'public.artists'::regclass) then
      raise exception 'artists has RLS off (f-search)';
    end if;
    if (select count(*) from pg_policies where schemaname = 'public' and tablename = 'artists') <> 1
       or not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'artists'
                      and policyname = 'artists select authenticated' and cmd = 'SELECT') then
      raise exception 'artists must have exactly the policy "artists select authenticated" (f-search)';
    end if;
    if not exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'artists_name_key_idx'
                   and indexdef ilike 'create unique index%')
       or not exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'artists_name_key_trgm_idx'
                      and indexdef ilike '%gin%gin_trgm_ops%') then
      raise exception 'artists indexes are missing or wrong (f-search)';
    end if;
    if not exists (select 1 from pg_attribute where attrelid = 'public.artists'::regclass and attname = 'name_key'
                   and attgenerated = 's') then
      raise exception 'artists.name_key must be a stored generated column (f-search)';
    end if;
    if exists (select 1 from pg_attribute where attrelid = 'public.events'::regclass and attname = 'artist_id' and not attisdropped) then
      raise exception 'events must not have an artist_id column (f-search)';
    end if;
    if (select count(*) from pg_trigger where tgrelid = 'public.events'::regclass
          and tgname in ('events_sync_artist_insert', 'events_sync_artist_update')) <> 2 then
      raise exception 'the events artist triggers are missing (f-search)';
    end if;
    if not exists (select 1 from pg_proc where oid = 'public.sync_event_artist()'::regprocedure and prosecdef)
       or has_function_privilege('anon', 'public.sync_event_artist()', 'execute')
       or has_function_privilege('authenticated', 'public.sync_event_artist()', 'execute') then
      raise exception 'sync_event_artist must be SECURITY DEFINER with no client execute (f-search)';
    end if;
    foreach v_fn in array v_fns loop
      if exists (select 1 from pg_proc where oid = v_fn::regprocedure and prosecdef) then
        raise exception '% must be SECURITY INVOKER (f-search)', v_fn;
      end if;
      if not exists (select 1 from pg_proc where oid = v_fn::regprocedure and proconfig @> array['search_path=""']) then
        raise exception '% must set search_path = empty (f-search)', v_fn;
      end if;
      if has_function_privilege('anon', v_fn, 'execute') or not has_function_privilege('authenticated', v_fn, 'execute') then
        raise exception '% grants are wrong (f-search)', v_fn;
      end if;
    end loop;
    if (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'search_events') <> 1 then
      raise exception 'search_events has more than one overload (f-search)';
    end if;

    -- 2. backfill invariants (over all rows, seed included).
    if exists (select 1 from public.events e where e.artist_name is not null
               and not exists (select 1 from public.artists a where a.name_key = lower(e.artist_name))) then
      raise exception 'an event has an artist_name with no artists row (f-search)';
    end if;
    if (select count(*) from public.events e join public.artists a on a.name_key = lower(e.artist_name)
         where e.source = 'seed' and e.source_id like 'seed-dc-%' and a.name = 'Daniel Caesar') <> 5 then
      raise exception 'the 5 seed-dc rows are not all linked to Daniel Caesar (f-search)';
    end if;

    -- 3. seed users and data.
    insert into auth.users (id, aud, role, email)
      values (v_a, 'authenticated', 'authenticated', 'rls-probe-zq-a@example.invalid'),
             (v_b, 'authenticated', 'authenticated', 'rls-probe-zq-b@example.invalid'),
             (v_c, 'authenticated', 'authenticated', 'rls-probe-zq-c@example.invalid'),
             (v_d, 'authenticated', 'authenticated', 'rls-probe-zq-d@example.invalid'),
             (v_e, 'authenticated', 'authenticated', 'rls-probe-zq-e@example.invalid'),
             (v_f, 'authenticated', 'authenticated', 'rls-probe-zq-f@example.invalid');
    update public.profiles set city = 'Probe Zq City' where id = v_a;
    update public.profiles set display_name = 'Probe Zq Bee' where id = v_b;
    insert into public.follows (follower_id, followee_id) values (v_a, v_b), (v_a, v_e), (v_a, v_f);
    insert into public.blocks (blocker_id, blocked_id) values (v_d, v_a);
    insert into public.follows (follower_id, followee_id) values (v_a, v_d);

    -- Probe Zq Caesar: three source rows on one past day, an older show, a near upcoming and a far (400 km) upcoming.
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Hall', 'Probe Zq City', v_t1, 'ticketmaster', 'probe-zq-c1', -43.0, 41.0, 'Probe Zq Caesar')
      returning id into v_c1;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Hall', 'Probe Zq City', v_t1, 'seatgeek', 'probe-zq-c2', -43.0, 41.0, 'PROBE ZQ CAESAR')
      returning id into v_c2;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Hall', 'Probe Zq City', v_t1, 'setlistfm', 'probe-zq-c3', -43.0, 41.0, 'Probe Zq Caesar')
      returning id into v_c3;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Hall', 'Probe Zq City', v_t4, 'setlistfm', 'probe-zq-c4', -43.0, 41.0, 'Probe Zq Caesar')
      returning id into v_c4;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Hall', 'Probe Zq City', v_t5, 'ticketmaster', 'probe-zq-c5', -43.0, 41.5, 'Probe Zq Caesar')
      returning id into v_c5;
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name)
      values ('Probe Zq Caesar', 'Probe Zq Far Hall', 'Probe Zq Far', v_t6, 'ticketmaster', 'probe-zq-c6', -46.6, 41.0, 'Probe Zq Caesar')
      returning id into v_c6;
    insert into public.wristbands (user_id, event_id, score, visibility) values
      (v_a, v_c3, 7, 'friends'), (v_b, v_c1, 9, 'friends'), (v_e, v_c2, 6, 'friends'), (v_f, v_c3, 5, 'friends'),
      (v_c, v_c1, 8, 'everyone'), (v_d, v_c2, 8, 'everyone');

    -- Other artists: friend_loves (Xray by b), blocked friend (Whiskey by d), stranger (Victor by c), near_you (Yankee),
    -- on_tour (Zulu, followed, upcoming 330 km away); a stranger-only show and a blocked-only show for search_suggest.
    insert into public.events (name, venue_name, venue_city, starts_at, source, source_id, venue_lat, venue_lng, artist_name) values
      ('Probe Zq Xray', 'Probe Zq Hall', 'Probe Zq City', v_t1 - interval '30 days', 'probe-zq', 'probe-zq-x1', -43.0, 41.0, 'Probe Zq Xray'),
      ('Probe Zq Xray', 'Probe Zq Hall', 'Probe Zq City', v_t5, 'probe-zq', 'probe-zq-x2', -43.0, 41.1, 'Probe Zq Xray'),
      ('Probe Zq Whiskey', 'Probe Zq Hall', 'Probe Zq City', v_t1 - interval '31 days', 'probe-zq', 'probe-zq-w1', -43.0, 41.0, 'Probe Zq Whiskey'),
      ('Probe Zq Victor', 'Probe Zq Hall', 'Probe Zq City', v_t1 - interval '32 days', 'probe-zq', 'probe-zq-v1', -43.0, 41.0, 'Probe Zq Victor'),
      ('Probe Zq Yankee', 'Probe Zq Hall', 'Probe Zq City', v_t5, 'probe-zq', 'probe-zq-y1', -43.0, 41.2, 'Probe Zq Yankee'),
      ('Probe Zq Zulu', 'Probe Zq Far Hall', 'Probe Zq Far', v_t6, 'probe-zq', 'probe-zq-z1', -46.0, 41.0, 'Probe Zq Zulu'),
      ('Big Probe Zq', 'Probe Zq Hall', 'Probe Zq City', v_t1 - interval '33 days', 'probe-zq', 'probe-zq-big', -43.0, 41.0, 'Big Probe Zq'),
      ('Xprobe Zq', 'Probe Zq Hall', 'Probe Zq City', v_t1 - interval '34 days', 'probe-zq', 'probe-zq-xp', -43.0, 41.0, 'Xprobe Zq');
    insert into public.wristbands (user_id, event_id, score, visibility)
      select v.u, e.id, v.s, v.vis
      from (values (v_b, 'probe-zq-x1', 10, 'friends'), (v_d, 'probe-zq-w1', 10, 'everyone'),
                   (v_c, 'probe-zq-v1', 10, 'everyone')) as v(u, sid, s, vis)
      join public.events e on e.source = 'probe-zq' and e.source_id = v.sid;
    insert into public.favourite_artists (user_id, artist_name) values (v_a, 'Probe Zq Zulu');

    -- 4. triggers: any casing gives one artist; photo rules; clearing or setting artist_name.
    select count(*) into v_n from public.artists where name_key = 'probe zq caesar';
    if v_n <> 1 then raise exception 'two casings of one artist gave % artists (f-search)', v_n; end if;
    insert into public.events (name, venue_name, starts_at, source, source_id, artist_name, image_url, thumb_url)
      values ('Probe Zq Single', 'Probe Zq Hall', v_t1, 'probe-zq', 'probe-zq-s1', 'Probe Zq Single',
              'https://example.com/one.jpg', 'https://example.com/one-t.jpg');
    insert into public.events (name, venue_name, starts_at, source, source_id, artist_name, image_url)
      values ('PROBE ZQ SINGLE', 'Probe Zq Hall', v_t1, 'probe-zq', 'probe-zq-s2', 'probe zq single', 'https://example.com/two.jpg');
    insert into public.events (name, venue_name, starts_at, source, source_id, artist_name, image_url)
      values ('Probe Zq Festival', 'Probe Zq Hall', v_t1, 'probe-zq', 'probe-zq-m1', 'Probe Zq Multi', 'https://example.com/poster.jpg');
    select image_url into v_text from public.artists where name_key = 'probe zq single';
    if v_text is distinct from 'https://example.com/one.jpg' then
      raise exception 'single-act photo was % (f-search)', v_text;
    end if;
    if (select image_url from public.artists where name_key = 'probe zq multi') is not null then
      raise exception 'a multi-act bill gave an artist a photo (f-search)';
    end if;
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('Probe Zq Late', 'Probe Zq Hall', v_t1, 'probe-zq', 'probe-zq-late') returning id into v_ev;
    update public.events set artist_name = 'Probe Zq Late' where id = v_ev;
    if not exists (select 1 from public.artists where name_key = 'probe zq late') then
      raise exception 'a merge that fills artist_name did not create the artist (f-search)';
    end if;
    update public.events set artist_name = null where id = v_ev;   -- must not fail
    insert into public.events (name, venue_name, starts_at, source, source_id, artist_name)
      values ('Probe Zq Foll', 'Probe Zq Hall', v_t1, 'probe-zq', 'probe-zq-f1', 'Probe Zq Foll');
    -- ingest_events path: a new artist arrives through the real ingest function.
    perform public.ingest_events(jsonb_build_array(jsonb_build_object(
      'source', 'ticketmaster', 'source_id', 'tm-probe-zq-ing', 'name', 'Probe Zq Ingest', 'artist_name', 'Probe Zq Ingest',
      'venue_name', 'Probe Zq Hall', 'venue_city', 'Probe Zq City', 'venue_country', 'CA', 'venue_lat', -43.0, 'venue_lng', 41.0,
      'starts_at', '2027-03-02T03:00:00Z', 'local_date', '2027-03-01', 'source_url', 'https://www.ticketmaster.ca/probe-zq')));
    if not exists (select 1 from public.artists where name_key = 'probe zq ingest') then
      raise exception 'ingest_events with a new artist did not create it (f-search)';
    end if;

    -- 5. as anon: no access to artists or any function.
    set local role anon;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    v_ok := false;
    begin perform 1 from public.artists limit 1; exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can read artists (f-search)'; end if;
    v_ok := false;
    begin perform 1 from public.search_suggest('probe'); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can run search_suggest (f-search)'; end if;
    v_ok := false;
    begin perform 1 from public.suggested_artists(); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can run suggested_artists (f-search)'; end if;
    v_ok := false;
    begin perform 1 from public.artist_shows(gen_random_uuid()); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can run artist_shows (f-search)'; end if;
    v_ok := false;
    begin perform public.follow_artist(gen_random_uuid()); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can run follow_artist (f-search)'; end if;
    v_ok := false;
    begin perform public.search_anchor(); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'anon can run search_anchor (f-search)'; end if;
    reset role;

    -- 6. as a.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);

    perform 1 from public.artists limit 1;   -- authenticated may read
    v_ok := false;
    begin insert into public.artists (name) values ('Probe Zq Client'); exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'a client can insert into artists (f-search)'; end if;
    v_ok := false;
    begin update public.artists set name = 'Probe Zq Client' where name_key = 'probe zq caesar'; exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'a client can update artists (f-search)'; end if;
    v_ok := false;
    begin delete from public.artists where name_key = 'probe zq caesar'; exception when insufficient_privilege then v_ok := true; end;
    if not v_ok then raise exception 'a client can delete from artists (f-search)'; end if;

    -- search_suggest: blank, short and wildcard queries give nothing; % and _ are literal.
    select count(*) into v_n from public.search_suggest('') ;
    select count(*) into v_n2 from public.search_suggest('   ');
    select count(*) into v_n3 from public.search_suggest(null);
    select count(*) into v_n4 from public.search_suggest('p');
    if (v_n, v_n2, v_n3, v_n4) is distinct from (0, 0, 0, 0) then
      raise exception 'search_suggest: blank/short queries gave %, %, %, % rows (f-search)', v_n, v_n2, v_n3, v_n4;
    end if;
    select count(*) into v_n from public.search_suggest('%%', 20);
    -- the fuzzy artist arm treats _ as a word break, so check the literal _ on shows and venues (escaped ILIKE only)
    select count(*) into v_n2 from public.search_suggest('probe_zq', 20, array['show', 'venue'], 41.0, -43.0);
    if (v_n, v_n2) is distinct from (0, 0) then
      raise exception 'search_suggest: wildcards matched (% / %) (f-search)', v_n, v_n2;
    end if;

    -- tiers and popularity: prefix artists (the 6-event Caesar before the 1-event Xray), then the word-prefix, then the substring.
    select array_agg(title order by ord) into v_texts
      from (select title, row_number() over () as ord
              from public.search_suggest('probe zq', 20, array['artist'], 41.0, -43.0)) t;
    if array_position(v_texts, 'Probe Zq Caesar') is null or array_position(v_texts, 'Big Probe Zq') is null
       or array_position(v_texts, 'Xprobe Zq') is null then
      raise exception 'search_suggest: artists missing: % (f-search)', v_texts;
    end if;
    if not (array_position(v_texts, 'Probe Zq Caesar') < array_position(v_texts, 'Probe Zq Xray')
            and array_position(v_texts, 'Probe Zq Xray') < array_position(v_texts, 'Big Probe Zq')
            and array_position(v_texts, 'Big Probe Zq') < array_position(v_texts, 'Xprobe Zq')) then
      raise exception 'search_suggest: tier or popularity order was % (f-search)', v_texts;
    end if;
    -- fuzzy: a misspelling still finds the artist.
    select count(*) into v_n from public.search_suggest('probe zq ceasar', 20, array['artist']) where title = 'Probe Zq Caesar';
    if v_n <> 1 then raise exception 'search_suggest: fuzzy match found % rows (f-search)', v_n; end if;

    -- kind order: artists, then shows, then venues; kinds filter; lim clamp.
    select array_agg(kind order by ord) into v_texts
      from (select kind, row_number() over () as ord from public.search_suggest('probe zq', 20, null, 41.0, -43.0)) t;
    if not (array_position(v_texts, 'artist') < array_position(v_texts, 'show')
            and array_position(v_texts, 'show') < array_position(v_texts, 'venue')) then
      raise exception 'search_suggest: kind order was % (f-search)', v_texts;
    end if;
    select count(*) into v_n from public.search_suggest('probe zq', 20, array['venue'], 41.0, -43.0) where kind <> 'venue';
    select count(*) into v_n2 from public.search_suggest('probe zq', 20, array['venue'], 41.0, -43.0);
    if v_n <> 0 or v_n2 = 0 then raise exception 'search_suggest: kinds => venue gave % other and % venue rows (f-search)', v_n, v_n2; end if;
    select count(*) into v_n from public.search_suggest('probe zq', 0, array['artist']);
    select count(*) into v_n2 from public.search_suggest('probe zq', 1000, array['artist']);
    if v_n <> 1 or v_n2 > 20 then raise exception 'search_suggest: lim gave %, % (f-search)', v_n, v_n2; end if;

    -- shows: mine or a followed friend's past show, a near upcoming show; not a stranger's, a blocked friend's or a far one.
    select count(*) into v_n from public.search_suggest('probe zq caesar', 20, array['show'], 41.0, -43.0);   -- the past day (one row for 3 sources) + near upcoming
    select count(*) into v_n2 from public.search_suggest('probe zq caesar', 20, array['show'], 41.0, -43.0) where not is_past;
    if (v_n, v_n2) is distinct from (2, 1) then
      raise exception 'search_suggest: Caesar show rows % / upcoming % (expected 2 / 1) (f-search)', v_n, v_n2;
    end if;
    select count(*) into v_n from public.search_suggest('probe zq xray', 20, array['show'], 41.0, -43.0);
    if v_n <> 2 then raise exception 'search_suggest: a friend''s past show and a near upcoming show gave % rows (f-search)', v_n; end if;
    select count(*) into v_n from public.search_suggest('probe zq victor', 20, array['show'], 41.0, -43.0);
    select count(*) into v_n2 from public.search_suggest('probe zq whiskey', 20, array['show'], 41.0, -43.0);
    if (v_n, v_n2) is distinct from (0, 0) then
      raise exception 'search_suggest: a stranger or blocked show leaked (% / %) (f-search)', v_n, v_n2;
    end if;
    select my_score into v_row from public.search_suggest('probe zq caesar', 20, array['show'], 41.0, -43.0) where is_past;
    if v_row.my_score is distinct from 7 then raise exception 'search_suggest: my_score was % (f-search)', v_row.my_score; end if;
    -- no point: the home city anchor still finds the near upcoming show; without a city there are no upcoming shows.
    select count(*) into v_n from public.search_suggest('probe zq caesar', 20, array['show']) where not is_past;
    reset role;
    update public.profiles set city = null where id = v_a;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    select count(*) into v_n2 from public.search_suggest('probe zq caesar', 20, array['show']) where not is_past;
    reset role;
    update public.profiles set city = 'Probe Zq City' where id = v_a;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    if (v_n, v_n2) is distinct from (1, 0) then
      raise exception 'search_suggest: home city anchor gave % upcoming, none gave % (f-search)', v_n, v_n2;
    end if;

    -- suggested_artists.
    select count(*) into v_n from public.suggested_artists(20, 41.0, -43.0) where name in ('Probe Zq Whiskey', 'Probe Zq Victor');
    if v_n <> 0 then raise exception 'suggested_artists: a blocked friend or stranger leaked (f-search)'; end if;
    select * into v_row from public.suggested_artists(20, 41.0, -43.0) where name = 'Probe Zq Xray';
    if v_row.reason is distinct from 'friend_loves' or v_row.friend_name is distinct from 'Probe Zq Bee' or v_row.friend_id is distinct from v_b then
      raise exception 'suggested_artists: Xray was % / % (f-search)', v_row.reason, v_row.friend_name;
    end if;
    select * into v_row from public.suggested_artists(20, 41.0, -43.0) where name = 'Probe Zq Yankee';
    if v_row.reason is distinct from 'near_you' or not v_row.on_tour then
      raise exception 'suggested_artists: Yankee was % on_tour % (f-search)', v_row.reason, v_row.on_tour;
    end if;
    select * into v_row from public.suggested_artists(20, 41.0, -43.0) where name = 'Probe Zq Zulu';
    if v_row.reason is distinct from 'on_tour' or not v_row.on_tour or not v_row.following then
      raise exception 'suggested_artists: Zulu was % on_tour % following % (f-search)', v_row.reason, v_row.on_tour, v_row.following;
    end if;
    select count(*) into v_n from public.suggested_artists(20, 41.0, -43.0) where name = 'Probe Zq Xray';
    if v_n <> 1 then raise exception 'suggested_artists: Xray appeared % times (f-search)', v_n; end if;
    -- friends' favourites stay private: b sees nothing of a's Zulu follow.
    reset role;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_b), true);
    select count(*) into v_n from public.suggested_artists(20, 41.0, -43.0) where name = 'Probe Zq Zulu' and reason = 'friend_loves';
    if v_n <> 0 then raise exception 'suggested_artists: a friend''s favourites leaked (f-search)'; end if;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);

    -- artist_shows.
    select id into v_art from public.artists where name_key = 'probe zq caesar';
    select count(*) into v_n from public.artist_shows(v_art, near_lng => 41.0, near_lat => -43.0);   -- 4 dates, not 6 rows
    if v_n <> 4 then raise exception 'artist_shows: % rows (expected 4 dates) (f-search)', v_n; end if;
    select * into v_row from public.artist_shows(v_art, near_lng => 41.0, near_lat => -43.0) where day = (v_t1 at time zone 'UTC')::date;
    if v_row.event_id is distinct from v_c3 or v_row.my_score is distinct from 7
       or v_row.friends_there_count <> 3 or jsonb_array_length(v_row.friends_there) <> 2
       or v_row.lat is distinct from -43.0 or v_row.lng is distinct from 41.0 then
      raise exception 'artist_shows: day row was % score % friends % (% shown) (f-search)',
        v_row.event_id, v_row.my_score, v_row.friends_there_count, jsonb_array_length(v_row.friends_there);
    end if;
    if exists (select 1 from public.artist_shows(v_art) s, jsonb_array_elements(s.friends_there) j
               where (j ->> 'id')::uuid in (v_c, v_d)) then
      raise exception 'artist_shows: a stranger or blocked user appeared (f-search)';
    end if;
    select count(*) into v_n from public.artist_shows(v_art, period => 'upcoming');
    select count(*) into v_n2 from public.artist_shows(v_art, period => 'past');
    select count(*) into v_n3 from public.artist_shows(v_art, period => 'bogus');
    if (v_n, v_n2, v_n3) is distinct from (2, 2, 4) then
      raise exception 'artist_shows: upcoming % past % unknown % (f-search)', v_n, v_n2, v_n3;
    end if;
    select count(*) into v_n from public.artist_shows(v_art, show_year => extract(year from v_t4 at time zone 'UTC')::int);
    if v_n <> 1 then raise exception 'artist_shows: year filter gave % rows (f-search)', v_n; end if;
    select count(*) into v_n from public.artist_shows(v_art, near => true, near_lng => 41.0, near_lat => -43.0);
    if v_n <> 3 then raise exception 'artist_shows: near gave % rows (expected 3) (f-search)', v_n; end if;
    select array_agg(day order by ord) into v_days
      from (select day, row_number() over () as ord from public.artist_shows(v_art, sort => 'bogus')) t;
    if v_days is distinct from array[(v_t6 at time zone 'UTC')::date, (v_t5 at time zone 'UTC')::date,
                                     (v_t1 at time zone 'UTC')::date, (v_t4 at time zone 'UTC')::date] then
      raise exception 'artist_shows: newest order was % (f-search)', v_days;
    end if;
    select array_agg(day order by ord) into v_days
      from (select day, row_number() over () as ord from public.artist_shows(v_art, sort => 'oldest')) t;
    if v_days[1] is distinct from (v_t4 at time zone 'UTC')::date or v_days[4] is distinct from (v_t6 at time zone 'UTC')::date then
      raise exception 'artist_shows: oldest order was % (f-search)', v_days;
    end if;
    select array_agg(day order by ord) into v_days
      from (select day, row_number() over () as ord
              from public.artist_shows(v_art, sort => 'closest', near_lng => 41.0, near_lat => -43.0)) t;
    if v_days[4] is distinct from (v_t6 at time zone 'UTC')::date or v_days[3] is distinct from (v_t5 at time zone 'UTC')::date then
      raise exception 'artist_shows: closest order was % (f-search)', v_days;
    end if;
    -- near with no point and no home city gives nothing, and distance is null.
    reset role;
    update public.profiles set city = null where id = v_a;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    select count(*) into v_n from public.artist_shows(v_art, near => true);
    select count(*) into v_n2 from public.artist_shows(v_art) where distance_m is not null;
    reset role;
    update public.profiles set city = 'Probe Zq City' where id = v_a;
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    if (v_n, v_n2) is distinct from (0, 0) then
      raise exception 'artist_shows: no anchor gave % near rows and % distances (f-search)', v_n, v_n2;
    end if;
    select count(*) into v_n from public.artist_shows(gen_random_uuid());
    if v_n <> 0 then raise exception 'artist_shows: an unknown artist gave % rows (f-search)', v_n; end if;

    -- follow_artist: idempotent, case-insensitive, unknown artist is P0002; search_suggest.following follows.
    perform public.follow_artist(v_art, true);
    perform public.follow_artist(v_art, true);
    select count(*) into v_n from public.favourite_artists where user_id = v_a and lower(artist_name) = 'probe zq caesar';
    select following into v_ok from public.search_suggest('probe zq caesar', 5, array['artist']);
    if v_n <> 1 or not v_ok then raise exception 'follow_artist twice gave % rows, following %  (f-search)', v_n, v_ok; end if;
    perform public.follow_artist(v_art, false);
    select count(*) into v_n from public.favourite_artists where user_id = v_a and lower(artist_name) = 'probe zq caesar';
    select following into v_ok from public.search_suggest('probe zq caesar', 5, array['artist']);
    if v_n <> 0 or v_ok then raise exception 'unfollow left % rows, following % (f-search)', v_n, v_ok; end if;
    select id into v_foll from public.artists where name_key = 'probe zq foll';
    reset role;
    insert into public.favourite_artists (user_id, artist_name) values (v_a, 'probe zq foll'), (v_a, 'PROBE ZQ FOLL');
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_a), true);
    perform public.follow_artist(v_foll, true);
    select count(*) into v_n from public.favourite_artists where user_id = v_a and lower(artist_name) = 'probe zq foll';
    perform public.follow_artist(v_foll, false);
    select count(*) into v_n2 from public.favourite_artists where user_id = v_a and lower(artist_name) = 'probe zq foll';
    if (v_n, v_n2) is distinct from (2, 0) then
      raise exception 'follow_artist with case variants gave % then % rows (f-search)', v_n, v_n2;
    end if;
    v_ok := false;
    begin perform public.follow_artist(gen_random_uuid(), true); exception when sqlstate 'P0002' then v_ok := true; end;
    if not v_ok then raise exception 'follow_artist accepted an unknown artist (f-search)'; end if;
    reset role;

    raise exception 'f-search probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- SeatGeek artist photos (20261204140000_seatgeek_artist_images.sql): a photo-less SeatGeek show takes its
-- artist's photo on insert and on the daily refresh; festivals, other sources and photo-less artists are
-- left alone. Same WBPRB sentinel: every row rolls back. Probe artists are 'Probe Zs%'.
do $$
declare
  v_img text; v_thumb text;
  v_row jsonb;
begin
  begin
    if has_function_privilege('authenticated', 'public.seatgeek_artist_image()', 'execute')
       or has_function_privilege('anon', 'public.seatgeek_artist_image()', 'execute') then
      raise exception 'seatgeek_artist_image is executable by a client role (sg-photo)';
    end if;

    -- A Ticketmaster single-act show gives 'Probe Zs Photo' its photo.
    perform public.ingest_events('[{"source":"ticketmaster","source_id":"tm-probe-zs-1","name":"Probe Zs Photo","artist_name":"Probe Zs Photo","venue_name":"Probe Zs Hall","venue_city":"Probe Zs City","starts_at":"2027-04-02T03:00:00Z","local_date":"2027-04-01","image_url":"https://img.example/zs.jpg","thumb_url":"https://img.example/zs-t.jpg"}]'::jsonb);

    -- 1. New SeatGeek show of that artist (another night, so no merge): takes the photo and thumb.
    perform public.ingest_events('[{"source":"seatgeek","source_id":"sg-probe-zs-1","name":"Probe Zs Photo","artist_name":"Probe Zs Photo","venue_name":"Probe Zs Hall","venue_city":"Probe Zs City","starts_at":"2027-05-02T03:00:00Z","local_date":"2027-05-01","category":"concert"}]'::jsonb);
    select image_url, thumb_url into v_img, v_thumb from public.events where source = 'seatgeek' and source_id = 'sg-probe-zs-1';
    if (v_img, v_thumb) is distinct from ('https://img.example/zs.jpg', 'https://img.example/zs-t.jpg') then
      raise exception 'SeatGeek show got image % thumb %, not the artist photo (sg-photo)', v_img, v_thumb;
    end if;

    -- 2. Festival and non-SeatGeek rows stay photo-less.
    perform public.ingest_events('[{"source":"seatgeek","source_id":"sg-probe-zs-fest","name":"Probe Zs Fest","artist_name":"Probe Zs Photo","venue_name":"Probe Zs Park","venue_city":"Probe Zs City","starts_at":"2027-06-02T03:00:00Z","local_date":"2027-06-01","category":"festival"},
                                   {"source":"setlistfm","source_id":"sl-probe-zs-1","name":"Probe Zs Photo","artist_name":"Probe Zs Photo","venue_name":"Probe Zs Club","venue_city":"Probe Zs Town","starts_at":"2027-07-02T03:00:00Z","local_date":"2027-07-01"}]'::jsonb);
    if (select count(*) from public.events where source_id in ('sg-probe-zs-fest', 'sl-probe-zs-1') and image_url is null) <> 2 then
      raise exception 'a festival or setlist.fm row took the artist photo or is missing (sg-photo)';
    end if;

    -- A SeatGeek show with its own image keeps it.
    perform public.ingest_events('[{"source":"seatgeek","source_id":"sg-probe-zs-own","name":"Probe Zs Photo","artist_name":"Probe Zs Photo","venue_name":"Probe Zs Hall","venue_city":"Probe Zs City","starts_at":"2027-09-02T03:00:00Z","local_date":"2027-09-01","category":"concert","image_url":"https://img.example/own.jpg"}]'::jsonb);
    if (select image_url from public.events where source = 'seatgeek' and source_id = 'sg-probe-zs-own') is distinct from 'https://img.example/own.jpg' then
      raise exception 'a SeatGeek show lost its own image (sg-photo)';
    end if;

    -- 3. Artist without a photo: null; the refresh after the artist gains one fills it.
    v_row := '{"source":"seatgeek","source_id":"sg-probe-zs-2","name":"Probe Zs Later","artist_name":"Probe Zs Later","venue_name":"Probe Zs Hall","venue_city":"Probe Zs City","starts_at":"2027-05-03T03:00:00Z","local_date":"2027-05-02","category":"concert"}'::jsonb;
    perform public.ingest_events(jsonb_build_array(v_row));
    if (select image_url from public.events where source = 'seatgeek' and source_id = 'sg-probe-zs-2') is not null then
      raise exception 'SeatGeek show of a photo-less artist got an image (sg-photo)';
    end if;
    perform public.ingest_events('[{"source":"ticketmaster","source_id":"tm-probe-zs-2","name":"Probe Zs Later","artist_name":"Probe Zs Later","venue_name":"Probe Zs Hall","venue_city":"Probe Zs City","starts_at":"2027-08-02T03:00:00Z","local_date":"2027-08-01","image_url":"https://img.example/zs2.jpg"}]'::jsonb);
    perform public.ingest_events(jsonb_build_array(v_row));
    select image_url, thumb_url into v_img, v_thumb from public.events where source = 'seatgeek' and source_id = 'sg-probe-zs-2';
    if (v_img, v_thumb) is distinct from ('https://img.example/zs2.jpg', null) then
      raise exception 'refresh after the artist gained a photo gave image % thumb % (sg-photo)', v_img, v_thumb;
    end if;

    raise exception 'sg-photo probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- Artist photos from Wikimedia (20261205120000_artist_photos.sql, 20261205120100_explore_photo_credit.sql):
-- queue and save RPCs (service role only), Ticketmaster priority in sync_event_artist, the SeatGeek copy
-- following the artist's current photo, read-time credits and the licence guard in explore_events /
-- explore_search. Same WBPRB sentinel: every row rolls back. Probe artists are 'Probe Wd %'; probe events
-- sit at open sea (lng 70 / lat -50) and every other artist is stamped as checked so the queue holds only probes.
do $$
declare
  v_wiki   text := 'https://upload.wikimedia.org/wikipedia/commons/a/ab/Probe_Wd.jpg';
  v_wthumb text := 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Probe_Wd.jpg/330px-Probe_Wd.jpg';
  v_gone   text := 'https://upload.wikimedia.org/wikipedia/commons/z/zz/Probe_Gone.jpg';
  v_page   text := 'https://commons.wikimedia.org/wiki/File:Probe_Wd.jpg';
  v_credit_text text := 'Raph_PH · CC BY 2.0';
  v_base   jsonb := jsonb_build_object('venue_name', 'Probe Wd Hall', 'venue_city', 'Probe Wd City',
                                       'venue_lat', -50, 'venue_lng', 70);
  v_from   timestamptz := now() - interval '40 days';
  v_soon uuid; v_old uuid; v_has uuid; v_bad uuid; v_url uuid; v_long uuid;
  v_sg1 uuid; v_sg2 uuid; v_tm uuid; v_past uuid; v_festival uuid;
  v_names text[];
  v_res jsonb;
  v_n int;
  v_img text; v_thumb text; v_credit text; v_curl text;
  v_stamp timestamptz;
  v_ok bool;
  v_fn text;
begin
  begin
    -- 1. privileges: the two RPCs are service-role only; the two trigger functions stay unreachable.
    foreach v_fn in array array['public.artist_photo_queue(int)', 'public.artist_photo_save(jsonb)'] loop
      if has_function_privilege('anon', v_fn, 'execute') or has_function_privilege('authenticated', v_fn, 'execute') then
        raise exception '% is executable by a client role (artist photos)', v_fn;
      end if;
      if not has_function_privilege('service_role', v_fn, 'execute') then
        raise exception '% is not executable by service_role (artist photos)', v_fn;
      end if;
    end loop;
    foreach v_fn in array array['public.seatgeek_artist_image()', 'public.sync_event_artist()'] loop
      if has_function_privilege('anon', v_fn, 'execute') or has_function_privilege('authenticated', v_fn, 'execute') then
        raise exception '% is executable by a client role (artist photos)', v_fn;
      end if;
    end loop;

    -- 2. queue: Soon (upcoming SeatGeek show) before Old; Has (photo) and Fresh (checked now) absent.
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'seatgeek', 'source_id', 'sg-probe-wd-1', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'category', 'concert', 'starts_at', (current_date + 10)::timestamptz + interval '20 hours',
      'local_date', (current_date + 10)::text)));
    insert into public.artists (name) values ('Probe Wd Old'), ('Probe Wd Bad'), ('Probe Wd Url'), ('Probe Wd Long');
    insert into public.artists (name, image_url) values ('Probe Wd Has', 'https://img.example/tm-has.jpg');
    insert into public.artists (name, photo_checked_at) values ('Probe Wd Fresh', now());
    update public.artists set photo_checked_at = now() where name not like 'Probe Wd %';
    select id into v_soon from public.artists where name = 'Probe Wd Soon';
    select id into v_old  from public.artists where name = 'Probe Wd Old';
    select id into v_bad  from public.artists where name = 'Probe Wd Bad';
    select id into v_url  from public.artists where name = 'Probe Wd Url';
    select id into v_long from public.artists where name = 'Probe Wd Long';
    select id into v_has  from public.artists where name = 'Probe Wd Has';
    if v_soon is null then raise exception 'ingest did not create Probe Wd Soon (artist photos)'; end if;

    select array_agg(q.name order by q.ord) into v_names
      from public.artist_photo_queue(50) with ordinality as q(id, name, ord);
    if v_names[1] is distinct from 'Probe Wd Soon'
       or (select array_agg(n order by n) from unnest(v_names) n)
          is distinct from array['Probe Wd Bad', 'Probe Wd Long', 'Probe Wd Old', 'Probe Wd Soon', 'Probe Wd Url'] then
      raise exception 'queue returned % (expected Soon first, then Bad/Long/Old/Url; never Has or Fresh) (artist photos)', v_names;
    end if;
    insert into public.artists (name) select 'Probe Wd Bulk ' || n from generate_series(1, 55) n;
    select count(*) into v_n from public.artist_photo_queue(500);
    if v_n <> 50 then raise exception 'queue(500) returned % rows, expected 50 (artist photos)', v_n; end if;
    delete from public.artists where name like 'Probe Wd Bulk %';

    -- 3. save: {id} stamps only; a malformed id is skipped.
    v_res := public.artist_photo_save(jsonb_build_array(jsonb_build_object('id', v_old), jsonb_build_object('id', 'not-a-uuid')));
    select image_url, image_credit, photo_checked_at into v_img, v_credit, v_stamp from public.artists where id = v_old;
    if v_img is not null or v_credit is not null or v_stamp is null or (v_res ->> 'checked')::int <> 1 or (v_res ->> 'photos')::int <> 0 then
      raise exception 'save {id} gave image %, credit %, stamp %, result % (artist photos)', v_img, v_credit, v_stamp, v_res;
    end if;

    -- A valid photo sets every field.
    v_res := public.artist_photo_save(jsonb_build_array(jsonb_build_object(
      'id', v_soon, 'image_url', v_wiki, 'thumb_url', v_wthumb, 'image_credit', v_credit_text, 'image_credit_url', v_page)));
    select image_url, thumb_url, image_credit, image_credit_url, photo_checked_at
      into v_img, v_thumb, v_credit, v_curl, v_stamp from public.artists where id = v_soon;
    if (v_img, v_thumb, v_credit, v_curl, v_stamp is not null) is distinct from (v_wiki, v_wthumb, v_credit_text, v_page, true)
       or (v_res ->> 'photos')::int <> 1 then
      raise exception 'save with a valid photo did not set every field: % (artist photos)', v_res;
    end if;

    -- A bad image host stores only the stamp (the credit is dropped with the image).
    perform public.artist_photo_save(jsonb_build_array(jsonb_build_object(
      'id', v_bad, 'image_url', 'https://evil.example/x.jpg', 'image_credit', 'x', 'image_credit_url', v_page)));
    select image_url, image_credit, photo_checked_at into v_img, v_credit, v_stamp from public.artists where id = v_bad;
    if v_img is not null or v_credit is not null or v_stamp is null then
      raise exception 'a foreign image host was stored (image %, credit %) (artist photos)', v_img, v_credit;
    end if;

    -- A bad credit URL becomes null; the text is kept.
    perform public.artist_photo_save(jsonb_build_array(jsonb_build_object(
      'id', v_url, 'image_url', v_wiki, 'image_credit', 'Someone · CC0', 'image_credit_url', 'https://evil.example/wiki/File:x')));
    select image_credit, image_credit_url into v_credit, v_curl from public.artists where id = v_url;
    if (v_credit, v_curl) is distinct from ('Someone · CC0', null) then
      raise exception 'bad credit url gave credit %, url % (artist photos)', v_credit, v_curl;
    end if;

    -- A 300-character credit with a newline is stored at 200 characters, no control characters.
    perform public.artist_photo_save(jsonb_build_array(jsonb_build_object(
      'id', v_long, 'image_url', v_wiki, 'image_credit', repeat('x', 150) || E'\n' || repeat('y', 149))));
    select image_credit into v_credit from public.artists where id = v_long;
    if char_length(v_credit) <> 200 or v_credit ~ '[[:cntrl:]]' then
      raise exception 'long credit stored with length % (artist photos)', char_length(v_credit);
    end if;

    -- A Ticketmaster (or any) photo is never replaced by save: only the stamp changes.
    perform public.artist_photo_save(jsonb_build_array(jsonb_build_object(
      'id', v_has, 'image_url', v_wiki, 'image_credit', v_credit_text, 'image_credit_url', v_page)));
    select image_url, image_credit, image_credit_url into v_img, v_credit, v_curl from public.artists where id = v_has;
    if (v_img, v_credit, v_curl) is distinct from ('https://img.example/tm-has.jpg', null, null) then
      raise exception 'save replaced an existing artist image: %, %, % (artist photos)', v_img, v_credit, v_curl;
    end if;

    -- 4. constraint: a credit needs an image.
    v_ok := false;
    begin
      update public.artists set image_credit = 'x' where id = v_old;
    exception when check_violation then
      v_ok := true;
    end;
    if not v_ok then raise exception 'image_credit was accepted on a photo-less artist (artist photos)'; end if;

    -- 5. a SeatGeek show of Soon takes the Wikimedia photo; a past show holds a Wikimedia photo its artist never had.
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'seatgeek', 'source_id', 'sg-probe-wd-2', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'category', 'concert', 'starts_at', (current_date + 12)::timestamptz + interval '20 hours',
      'local_date', (current_date + 12)::text)));
    select id, image_url, thumb_url into v_sg2, v_img, v_thumb from public.events where source_id = 'sg-probe-wd-2';
    if (v_img, v_thumb) is distinct from (v_wiki, v_wthumb) then
      raise exception 'SeatGeek show got image %, thumb % instead of the Wikimedia photo (artist photos)', v_img, v_thumb;
    end if;
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'setlistfm', 'source_id', 'sl-probe-wd-1', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'starts_at', (current_date - 20)::timestamptz + interval '20 hours', 'local_date', (current_date - 20)::text)));
    update public.events set image_url = v_gone, thumb_url = v_gone where source_id = 'sl-probe-wd-1';
    select id into v_past from public.events where source_id = 'sl-probe-wd-1';

    -- A setlist.fm or SeatGeek row with a Wikimedia URL never writes it to artists.
    perform public.ingest_events(jsonb_build_array(
      v_base || jsonb_build_object('source', 'setlistfm', 'source_id', 'sl-probe-wd-2', 'name', 'Probe Wd Other',
        'artist_name', 'Probe Wd Other', 'starts_at', (current_date - 21)::timestamptz + interval '20 hours',
        'local_date', (current_date - 21)::text, 'image_url', v_wiki),
      v_base || jsonb_build_object('source', 'seatgeek', 'source_id', 'sg-probe-wd-3', 'name', 'Probe Wd Other',
        'artist_name', 'Probe Wd Other', 'category', 'concert',
        'starts_at', (current_date + 15)::timestamptz + interval '20 hours', 'local_date', (current_date + 15)::text,
        'image_url', v_wiki)));
    if (select image_url from public.artists where name = 'Probe Wd Other') is not null
       or (select image_url from public.events where source_id = 'sg-probe-wd-3') is not null then
      raise exception 'a Wikimedia-hosted event image reached artists or stayed on a photo-less artist''s show (artist photos)';
    end if;

    -- The first show predates its artist photo. It should benefit without another ingest.
    select id into strict v_sg1 from public.events
      where source_id = 'sg-probe-wd-1' and image_url is null and thumb_url is null;
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'seatgeek', 'source_id', 'sg-probe-wd-fest', 'name', 'Probe Wd Soon Festival',
      'category', 'festival', 'artist_name', 'Probe Wd Soon',
      'starts_at', (current_date + 16)::timestamptz + interval '20 hours',
      'local_date', (current_date + 16)::text)));
    select id into strict v_festival from public.events where source_id = 'sg-probe-wd-fest';

    -- 6. read-time credit and the licence guard, through both RPCs.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', gen_random_uuid()), true);
    for v_fn in select unnest(array['explore_events', 'explore_search']) loop
      with results as (
        select id, image_url, thumb_url, image_credit, image_credit_url
          from public.explore_events(69.9, -50.1, 70.1, -49.9, from_ts => v_from)
          where v_fn = 'explore_events'
        union all
        select id, image_url, thumb_url, image_credit, image_credit_url
          from public.explore_search('Probe Wd Soon', from_ts => v_from, lim => 20)
          where v_fn = 'explore_search'
      )
      select count(distinct id) into v_n from results
       where (id = v_sg1 and (image_url, thumb_url, image_credit, image_credit_url)
              is not distinct from (v_wiki, v_wthumb, v_credit_text, v_page))
          or (id = v_festival and (image_url, thumb_url, image_credit, image_credit_url) is null);
      if v_n <> 2 then
        raise exception '% failed late artist photo or festival exclusion', v_fn;
      end if;
    end loop;
    select image_url, image_credit, image_credit_url into v_img, v_credit, v_curl
      from public.explore_events(69.9, -50.1, 70.1, -49.9, from_ts => v_from) where id = v_sg2;
    if (v_img, v_credit, v_curl) is distinct from (v_wiki, v_credit_text, v_page) then
      raise exception 'explore_events gave image %, credit %, page % for a Wikimedia show (artist photos)', v_img, v_credit, v_curl;
    end if;
    select image_url, image_credit, image_credit_url into v_img, v_credit, v_curl
      from public.explore_search('Probe Wd Soon', from_ts => v_from, lim => 20) where id = v_sg2;
    if (v_img, v_credit, v_curl) is distinct from (v_wiki, v_credit_text, v_page) then
      raise exception 'explore_search gave image %, credit %, page % for a Wikimedia show (artist photos)', v_img, v_credit, v_curl;
    end if;
    select image_url, thumb_url, image_credit into v_img, v_thumb, v_credit
      from public.explore_events(69.9, -50.1, 70.1, -49.9, from_ts => v_from) where id = v_past;
    if v_img is not null or v_thumb is not null or v_credit is not null then
      raise exception 'explore_events returned an uncredited Wikimedia image (guard) (artist photos)';
    end if;
    select image_url, thumb_url, image_credit into v_img, v_thumb, v_credit
      from public.explore_search('Probe Wd Soon', from_ts => v_from, lim => 20) where id = v_past;
    if v_img is not null or v_thumb is not null or v_credit is not null then
      raise exception 'explore_search returned an uncredited Wikimedia image (guard) (artist photos)';
    end if;
    reset role;

    -- 7. Ticketmaster wins: a single-act show replaces the Wikimedia photo and clears the credit;
    -- a second Ticketmaster show does not replace the first.
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'ticketmaster', 'source_id', 'tm-probe-wd-1', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'starts_at', (current_date + 11)::timestamptz + interval '20 hours', 'local_date', (current_date + 11)::text,
      'image_url', 'https://img.example/tm.jpg')));
    select image_url, image_credit, image_credit_url into v_img, v_credit, v_curl from public.artists where id = v_soon;
    if (v_img, v_credit, v_curl) is distinct from ('https://img.example/tm.jpg', null, null) then
      raise exception 'a Ticketmaster show did not replace the Wikimedia photo (artist photos)';
    end if;
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'ticketmaster', 'source_id', 'tm-probe-wd-2', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'starts_at', (current_date + 14)::timestamptz + interval '20 hours', 'local_date', (current_date + 14)::text,
      'image_url', 'https://img.example/tm2.jpg')));
    if (select image_url from public.artists where id = v_soon) is distinct from 'https://img.example/tm.jpg' then
      raise exception 'a second Ticketmaster show replaced the first photo (artist photos)';
    end if;
    select id into v_tm from public.events where source_id = 'tm-probe-wd-1';

    -- The SeatGeek show still holds the old URL: hidden at read time, with null credit for the Ticketmaster show.
    set local role authenticated;
    perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', gen_random_uuid()), true);
    select image_url, image_credit, image_credit_url into v_img, v_credit, v_curl
      from public.explore_events(69.9, -50.1, 70.1, -49.9, from_ts => v_from) where id = v_tm;
    if (v_img, v_credit, v_curl) is distinct from ('https://img.example/tm.jpg', null, null) then
      raise exception 'explore_events gave image %, credit % for a Ticketmaster image (artist photos)', v_img, v_credit;
    end if;
    select image_url, thumb_url, image_credit into v_img, v_thumb, v_credit
      from public.explore_events(69.9, -50.1, 70.1, -49.9, from_ts => v_from) where id = v_sg2;
    if v_img is not null or v_thumb is not null or v_credit is not null then
      raise exception 'a stale Wikimedia copy was returned after the Ticketmaster switch (artist photos)';
    end if;
    reset role;

    -- 8. the next SeatGeek refresh moves the show to the Ticketmaster photo.
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'seatgeek', 'source_id', 'sg-probe-wd-2', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'category', 'concert', 'starts_at', (current_date + 12)::timestamptz + interval '20 hours',
      'local_date', (current_date + 12)::text)));
    if (select image_url from public.events where id = v_sg2) is distinct from 'https://img.example/tm.jpg' then
      raise exception 'SeatGeek refresh did not take the Ticketmaster photo (artist photos)';
    end if;

    -- Wrong-photo runbook: the artist is cleared, a show holding its Wikimedia photo goes photo-less on refresh.
    update public.artists set image_url = v_wiki, thumb_url = v_wthumb, image_credit = v_credit_text, image_credit_url = v_page
     where id = v_soon;
    update public.events set image_url = v_wiki where id = v_sg2;   -- fires the SeatGeek trigger: copies the artist's photo
    update public.artists
       set image_url = null, thumb_url = null, image_credit = null, image_credit_url = null, photo_checked_at = 'infinity'
     where name_key = lower('Probe Wd Soon');
    perform public.ingest_events(jsonb_build_array(v_base || jsonb_build_object(
      'source', 'seatgeek', 'source_id', 'sg-probe-wd-2', 'name', 'Probe Wd Soon', 'artist_name', 'Probe Wd Soon',
      'category', 'concert', 'starts_at', (current_date + 12)::timestamptz + interval '20 hours',
      'local_date', (current_date + 12)::text)));
    select image_url, thumb_url into v_img, v_thumb from public.events where id = v_sg2;
    if v_img is not null or v_thumb is not null then
      raise exception 'SeatGeek refresh kept a removed Wikimedia photo: %, % (artist photos)', v_img, v_thumb;
    end if;
    if exists (select 1 from public.artist_photo_queue(50) where id = v_soon) then
      raise exception 'an artist cleared with photo_checked_at = infinity was queued again (artist photos)';
    end if;

    raise exception 'artist photos probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- Genre refreshes must never change photo eligibility or expose a write path to app users.
do $$
declare
  artist_id uuid;
  batch jsonb;
begin
  if has_function_privilege('authenticated', 'public.artist_metadata_save(jsonb)', 'execute')
     or has_function_privilege('anon', 'public.artist_metadata_save(jsonb)', 'execute')
     or has_function_privilege('authenticated', 'public.artist_metadata_queue(int)', 'execute')
     or has_function_privilege('anon', 'public.artist_metadata_queue(int)', 'execute') then
    raise exception 'artist metadata RPCs must be private';
  end if;
  begin
    insert into public.artists(name, image_url)
      values ('Probe genres ' || gen_random_uuid(), 'https://example.org/artist.jpg')
      returning id into artist_id;
    batch := jsonb_build_array(jsonb_build_object(
      'id', artist_id, 'genres_only', true, 'genres', array['indie rock', 'rock']));
    perform public.artist_metadata_save(batch);
    perform public.artist_metadata_save(batch);
    if not exists (
      select from public.artists where id = artist_id and genres = array['indie rock', 'rock']
        and genres_checked_at is not null and photo_checked_at is null
        and image_url = 'https://example.org/artist.jpg'
    ) then raise exception 'genre refresh failed or modified photo state'; end if;

    perform public.artist_metadata_save(jsonb_build_array(jsonb_build_object('id', artist_id)));
    if not exists (select from public.artists where id = artist_id and cardinality(genres) = 0
                   and photo_checked_at is not null and image_url = 'https://example.org/artist.jpg')
    then raise exception 'ambiguous refresh retained tags or changed the photo'; end if;
    raise exception 'genre probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$;

-- The genre lane fills the run and checks followed artists, then artists with upcoming shows, first.
do $$
declare
  fan uuid := gen_random_uuid();
  tag text := left(replace(gen_random_uuid()::text, '-', ''), 8);
  queued text[];
begin
  begin
    -- Isolate the probe: everything else is already checked, so only probe artists are due.
    update public.artists set genres_checked_at = now(), photo_checked_at = now();
    insert into auth.users (id, aud, role, email)
      values (fan, 'authenticated', 'authenticated', 'rls-probe-genre-queue@example.invalid');
    insert into public.artists (name, image_url)
      select 'Probe Queue ' || tag || ' ' || g, 'https://example.org/artist.jpg' from generate_series(1, 12) g;
    insert into public.favourite_artists (user_id, artist_name) values (fan, 'Probe Queue ' || tag || ' 12');
    insert into public.events (name, venue_name, starts_at, source, source_id, artist_name)
      values ('Probe queue show', 'Probe Venue', now() + interval '3 days', 'rls-probe', 'probe-genre-queue-' || tag,
              'Probe Queue ' || tag || ' 11');

    select array_agg(q.name order by q.ord) filter (where q.genres_only) into queued
      from public.artist_metadata_queue(50) with ordinality as q(id, name, genres_only, ord)
     where q.name like 'Probe Queue ' || tag || ' %';
    if cardinality(queued) is distinct from 12 then
      raise exception 'genre lane did not fill the run past 10 artists: %', queued;
    end if;
    if queued[1] <> 'Probe Queue ' || tag || ' 12' or queued[2] <> 'Probe Queue ' || tag || ' 11' then
      raise exception 'genre lane did not put followed, then upcoming, artists first: %', queued;
    end if;
    raise exception 'genre queue probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$;

-- #208. The input array stands in for the map's area, date and category filters.
do $$
declare
  viewer uuid := gen_random_uuid();
  stranger uuid := gen_random_uuid();
  shows uuid[] := array(select gen_random_uuid() from generate_series(1, 12));
  visible uuid[];
  picks uuid[];
  reasons text[];
begin
  if has_function_privilege('anon', 'public.explore_picks(uuid[])', 'execute') then
    raise exception 'anonymous callers can read Explore picks';
  end if;
  begin
    insert into auth.users(id, aud, role, email) values
      (viewer, 'authenticated', 'authenticated', 'picks-viewer@example.invalid'),
      (stranger, 'authenticated', 'authenticated', 'picks-other@example.invalid');
    insert into public.events(id, name, artist_name, venue_name, starts_at, category, source, source_id)
      select shows[n], act, act, 'Probe Hall',
             now() + case when n = 6 then interval '-1 day' else interval '1 day' end,
             case when n = 7 then 'festival' else 'concert' end,
             'rls-probe', 'picks-' || n
        from unnest(array['Pick Similar','Pick Logged','Pick Follow','Pick Logged','Pick Stranger',
                          'Pick Follow','Pick Follow','Pick Low','Pick Low','Pick Follow',
                          'Pick Follow','Pick Follow']) with ordinality as sample(act, n);
    update public.artists set genres = array['probe jazz'] where name in ('Pick Similar', 'Pick Follow');
    insert into public.wristbands(user_id, event_id, score, visibility)
      values (stranger, shows[5], 10, 'everyone');
    insert into public.favourite_artists(user_id, artist_name) values (stranger, 'Pick Stranger');
    visible := shows[1:9] || array[shows[3], shows[10]];
    set local role authenticated;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', viewer, 'role', 'authenticated')::text, true);
    if exists (select from public.explore_picks(visible)) then
      raise exception 'Explore used another account for a new viewer';
    end if;
    insert into public.wristbands(user_id, event_id, score) values
      (viewer, shows[4], 6), (viewer, shows[8], 5);
    insert into public.favourite_artists(user_id, artist_name) values (viewer, 'pick follow');
    select array_agg(p.id order by p.ordinality), array_agg(p.reason order by p.ordinality)
      into picks, reasons from public.explore_picks(visible) with ordinality p;
    if picks is distinct from array[shows[3], shows[10], shows[2], shows[1]]
       or reasons is distinct from array['You follow Pick Follow', 'You follow Pick Follow',
                                         'You logged Pick Logged', 'Matches your interest in probe jazz'] then
      raise exception 'unexpected Explore picks or reasons: %, %', picks, reasons;
    end if;
    if (select count(*) from public.explore_picks(shows)) <> 6 then  -- past the old cap of 5
      raise exception 'Explore pick count failed';
    end if;
    delete from public.favourite_artists where user_id = viewer;
    select array_agg(p.id) into picks from public.explore_picks(visible) p;
    if picks is distinct from array[shows[2]] then
      raise exception 'Explore retained unfollowed artist or genre';
    end if;
    -- Explicit genre_preferences also match events.genres and stay private to the viewer.
    reset role;
    update public.events set genres = array['probe synth'] where id = shows[5];
    insert into public.genre_preferences(user_id, genre) values (stranger, 'probe synth');
    set local role authenticated;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', viewer, 'role', 'authenticated')::text, true);
    select array_agg(p.id) into picks from public.explore_picks(visible) p;
    if picks is distinct from array[shows[2]] then
      raise exception 'Explore leaked another account genre preference';
    end if;
    insert into public.genre_preferences(user_id, genre) values (viewer, 'probe synth');
    select array_agg(p.id order by p.ordinality), array_agg(p.reason order by p.ordinality)
      into picks, reasons from public.explore_picks(visible) with ordinality p;
    if picks is distinct from array[shows[2], shows[5]]
       or reasons is distinct from array['You logged Pick Logged', 'Matches your interest in probe synth'] then
      raise exception 'Explore did not match genre_preferences against events.genres: %, %', picks, reasons;
    end if;
    reset role;
    raise exception 'Explore picks probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then null;
  end;
end
$$;
-- Search budget. Roll back the synthetic counters even on a successful probe.
do $$
declare
  caller uuid := gen_random_uuid();
  counter_key text := 'user:' || caller::text || ':' || to_char(now() at time zone 'UTC', 'YYYY-MM-DD');
begin
  if has_function_privilege('anon', 'public.take_search_budget(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.take_search_budget(uuid)', 'execute')
     or not has_function_privilege('service_role', 'public.take_search_budget(uuid)', 'execute') then
    raise exception 'invalid search budget privileges';
  end if;
  begin
    insert into public.event_import_runs (run_key, imported) values (counter_key, 29);
    if public.take_search_budget(caller) is not true then
      raise exception 'last search should be accepted';
    end if;
    if public.take_search_budget(caller) is not false then
      raise exception 'search over the limit should be denied';
    end if;
    if (select imported from public.event_import_runs where run_key = counter_key) is distinct from 30 then
      raise exception 'existing count must stop at 30';
    end if;
    if public.take_search_budget(gen_random_uuid()) is not true then
      raise exception 'another user should have their own allowance';
    end if;
    raise exception 'search budget probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then
    null;
  end;
end
$$ language plpgsql;

-- #207. Genre overlap wins over popularity, then the earliest local show wins.
do $$
declare
  viewer uuid := gen_random_uuid();
  target_id uuid;
  ranked text[];
  picked uuid;
begin
  if has_function_privilege('anon', 'public.similar_shows(uuid,double precision,double precision)', 'execute') then
    raise exception 'anonymous access to similar shows';
  end if;
  begin
    insert into auth.users(id, aud, role, email)
      values (viewer, 'authenticated', 'authenticated', 'similar-shows@example.invalid');
    insert into public.events(name, artist_name, venue_name, venue_city, starts_at,
                              source, source_id, venue_lat, venue_lng, category)
      select act, act, 'Probe Hall', 'Probe Town', now() + days * interval '1 day',
             'rls-probe', act || days::text, lat, -114, case when act <> 'Sim Soon' then 'concert' end
        from (values ('Sim Target', 1, 51), ('Sim Close', 9, 51),
                     ('Sim Popular', 8, 51), ('Sim Popular', 5, 51),
                     ('Sim Soon', 2, 51), ('Sim Later', 3, 51),
                     ('Sim Past', -2, 51), ('Sim Away', 1, 60), ('Sim Other', 1, 51)
             ) as samples(act, days, lat);
    update public.artists set genres = case
      when name in ('Sim Target','Sim Close','Sim Past','Sim Away') then array['sim-rock','sim-pop']
      when name = 'Sim Other' then array['sim-folk']
      else array['sim-rock'] end
      where name like 'Sim %';
    select id into strict target_id from public.artists where name = 'Sim Target';
    select id into strict picked from public.events where source_id = 'Sim Popular5' and source = 'rls-probe';

    set local role authenticated;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', viewer, 'role', 'authenticated')::text, true);
    if exists (select from public.similar_shows(target_id)) then
      raise exception 'recommendation without a location or profile city';
    end if;
    select array_agg(s.artist_name order by s.ordinality) into ranked
      from public.similar_shows(target_id, -114, 51) with ordinality s;
    if ranked is distinct from array['Sim Close','Sim Popular','Sim Soon'] then
      raise exception 'unexpected similar artists %', ranked;
    end if;
    if not exists (select from public.similar_shows(target_id, -114, 51)
                    where id = picked and shared_genre = 'sim-rock' and local_date is not null) then
      raise exception 'incorrect recommended event or genre';
    end if;
    reset role;
    update public.profiles set city = 'Probe Town' where id = viewer;
    set local role authenticated;
    if not exists (select from public.similar_shows(target_id) where id = picked) then
      raise exception 'profile city did not supply a fallback for similar shows';
    end if;
    reset role;
    update public.artists set genres = '{}' where id = target_id;
    set local role authenticated;
    if exists (select from public.similar_shows(target_id, -114, 51)) then
      raise exception 'similar shows appeared without shared genres';
    end if;
    reset role;
    raise exception 'similar shows probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then null;
  end;
end
$$;

-- Genre preferences (#236) remain private even between signed-in accounts.
do $$
declare
  viewer uuid := gen_random_uuid();
  other_user uuid := gen_random_uuid();
begin
  if has_table_privilege('anon', 'public.genre_preferences', 'SELECT,INSERT,UPDATE,DELETE')
     or has_table_privilege('authenticated', 'public.genre_preferences', 'UPDATE,TRUNCATE') then
    raise exception 'Unexpected genre preference grants';
  end if;
  insert into auth.users (id, aud, role, email)
    select id, 'authenticated', 'authenticated', id::text || '@example.test'
    from unnest(array[viewer, other_user]) as u(id);

  perform set_config('request.jwt.claims', json_build_object('sub', viewer)::text, true);
  set local role authenticated;
  insert into public.genre_preferences (genre) values ('indie rock'), ('jazz');
  begin
    insert into public.genre_preferences (genre) values ('jazz');
    raise exception 'Duplicate genre accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into public.genre_preferences (genre) values (' Jazz ');
    raise exception 'Unnormalized genre accepted';
  exception when check_violation then null;
  end;
  delete from public.genre_preferences where genre = 'jazz';
  if (select count(*) from public.genre_preferences where user_id = viewer) <> 1 then
    raise exception 'Owner could not manage genre choices';
  end if;

  perform set_config('request.jwt.claims', json_build_object('sub', other_user)::text, true);
  if exists (select from public.genre_preferences where user_id = viewer) then
    raise exception 'Another account could read genre choices';
  end if;
  delete from public.genre_preferences where user_id = viewer;
  if found then raise exception 'Another account deleted genre choices'; end if;
  begin
    insert into public.genre_preferences (user_id, genre) values (viewer, 'pop');
    raise exception 'Another account added genre choices';
  exception when insufficient_privilege then null;
  end;

  reset role;
  delete from auth.users where id = viewer;
  if exists (select from public.genre_preferences where user_id = viewer) then
    raise exception 'Deleted account retained genre choices';
  end if;
  raise exception 'Roll back genre probe' using errcode = 'WBPRB';
exception when sqlstate 'WBPRB' then null;
end
$$ language plpgsql;

-- Story photos (#245) require public visibility even when the viewer owns the log.
do $$
declare
  viewer uuid := gen_random_uuid();
  author uuid := gen_random_uuid();
  blocked uuid := gen_random_uuid();
  tag text := gen_random_uuid()::text;
  first_show uuid;
  story record;
begin
  if has_function_privilege('anon', 'public.discover_stories(text[])', 'execute') then
    raise exception 'Anonymous story access';
  end if;
  insert into auth.users(id, aud, role, email)
    select id, 'authenticated', 'authenticated', id::text || '@example.invalid'
      from unnest(array[viewer, author, blocked]) as u(id);
  insert into public.blocks(blocker_id, blocked_id) values (viewer, blocked);
  insert into public.events(name, venue_name, starts_at, source, source_id, genres)
    select 'Story ' || i, 'Hall', now() - i * interval '1 hour', 'rls-probe', tag || i,
           case when i = 0 then array['other-' || tag] else array[tag] end
      from generate_series(-1, 13) i;
  select id into strict first_show from public.events where source_id = tag || '1';
  insert into public.wristbands(user_id, event_id, score, visibility, created_at)
    select author, id, 8, 'everyone', now() - interval '1 hour'
      from public.events where source = 'rls-probe' and source_id like tag || '%';
  insert into public.wristbands(user_id, event_id, score, visibility) values
    (viewer, first_show, 8, 'friends'), (blocked, first_show, 9, 'everyone');
  insert into public.wristband_photos(wristband_id, owner_id, path, position)
    select w.id, w.user_id, w.user_id::text || '/' || w.id::text || '_1.jpg', 0
      from public.wristbands w where w.user_id in (author, viewer, blocked);

  set local role authenticated;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', viewer, 'role', 'authenticated')::text, true);
  if exists (select from public.discover_stories('{}'))
     or (select count(*) from public.discover_stories(array[tag])) <> 12 then
    raise exception 'Empty preferences or story limit failed';
  end if;
  select * into strict story from public.discover_stories(array[tag,tag]) limit 1;
  if story.event->>'id' is distinct from first_show::text
     or jsonb_array_length(story.photos) <> 1
     or split_part(story.photos->0->>'path', '/', 1) is distinct from author::text then
    raise exception 'Unexpected story order, genre, block or visibility';
  end if;
  reset role;
  update public.wristbands set visibility = 'everyone' where user_id = viewer and event_id = first_show;
  insert into public.wristband_photos(wristband_id, owner_id, path, position)
    select w.id, viewer, viewer::text || '/' || w.id::text || '_' || (i + 1) || '.jpg', i
      from public.wristbands w cross join generate_series(1, 3) i
     where w.user_id = viewer and w.event_id = first_show;
  set local role authenticated;
  select * into strict story from public.discover_stories(array[tag]) where event->>'id' = first_show::text;
  if jsonb_array_length(story.photos) <> 4
     or (select array_agg((pic->>'position')::int order by ord)
           from jsonb_array_elements(story.photos) with ordinality as p(pic, ord))
        is distinct from array[0, 1, 2, 3] then
    raise exception 'Story did not keep the four newest photos in album order';
  end if;
  reset role;
  update public.wristbands set visibility = 'friends' where user_id = viewer and event_id = first_show;
  update public.events set starts_at = now() - interval '8 days'
    where genres = array[tag] and id <> first_show and starts_at <= now();
  delete from public.wristband_photos where owner_id = author and wristband_id in
    (select id from public.wristbands where event_id = first_show);
  set local role authenticated;
  if exists (select from public.discover_stories(array[tag])) then
    raise exception 'Old, future or photo-less show in stories';
  end if;
  raise exception 'Roll back story probe' using errcode = 'WBPRB';
exception when sqlstate 'WBPRB' then null;
end
$$ language plpgsql;

-- Ticketmaster genre metadata (#238) survives sparse and cross-source refreshes.
do $$
declare
  sid text := gen_random_uuid()::text;
  show_row jsonb := jsonb_build_object('source', 'ticketmaster', 'source_id', sid,
    'name', sid, 'venue_name', 'Genre Hall', 'starts_at', '2026-12-01T02:00:00Z');
begin
  perform public.ingest_events(jsonb_build_array(show_row || '{"genres":["Rock","rock","Undefined",42]}'::jsonb));
  if not exists (select from public.events where source_id = sid and genres = array['rock']) then
    raise exception 'Missing or duplicate genres on insert';
  end if;
  perform public.ingest_events(jsonb_build_array(show_row || '{"genres":["pop"]}'::jsonb, show_row));
  if not exists (select from public.events where source_id = sid and genres = array['pop']) then
    raise exception 'Genre refresh or sparse update failed';
  end if;
  show_row := show_row || jsonb_build_object('name', 'Second ' || sid, 'source_id', 'second-' || sid);
  perform public.ingest_events(jsonb_build_array(
    show_row || '{"source":"seatgeek"}'::jsonb,
    show_row || '{"genres":["jazz"]}'::jsonb));
  if not exists (select from public.events where source = 'seatgeek'
                 and source_id = 'second-' || sid and genres = array['jazz']) then
    raise exception 'Missing genres on merged event';
  end if;
  raise exception 'Roll back genre import probe' using errcode = 'WBPRB';
exception when sqlstate 'WBPRB' then null;
end
$$ language plpgsql;

-- DF-4. Use the same UUID for the show and newest wristband to exercise the
-- last cursor field. Artist and community posts are distinct even on a tie.
do $$
declare
  viewer uuid := gen_random_uuid();
  author uuid := gen_random_uuid();
  other_author uuid := gen_random_uuid();
  show_id uuid := gen_random_uuid();
  other_log uuid := gen_random_uuid();
  own_log uuid := gen_random_uuid();
  stamp timestamptz := '2099-05-01 12:00:00.123456+00';
  post record;
begin
  if has_function_privilege('anon','public.discover_feed(int,timestamptz,uuid,boolean)','execute') then
    raise exception 'Discover feed available to anonymous callers';
  end if;
  begin
    insert into auth.users(id, aud, role, email) values
      (viewer, 'authenticated', 'authenticated', 'df4-viewer@example.invalid'),
      (author, 'authenticated', 'authenticated', 'df4-author@example.invalid'),
      (other_author, 'authenticated', 'authenticated', 'df4-other@example.invalid');
    insert into public.events(id, name, artist_name, tour_name, venue_name, starts_at, source, source_id)
      values (show_id, 'Probe show', 'Probe DF4', 'Tour', 'Hall', now(), 'rls-probe', 'df4');
    insert into public.favourite_artists(user_id, artist_name) values (viewer, 'probe df4');
    insert into public.wristbands(id, user_id, event_id, score, note, visibility, created_at) values
      (show_id, author, show_id, 9, 'what a Nazi_party mess', 'everyone', stamp),
      (other_log, other_author, show_id, 8, 'great show', 'everyone', stamp - interval '1 second');
    insert into public.wristband_photos(wristband_id, owner_id, path, position)
      select w.id, w.user_id, w.user_id::text || '/' || w.id::text || '_1.jpg', 0
        from public.wristbands w where w.event_id = show_id;

    set local role authenticated;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', viewer, 'role', 'authenticated')::text, true);
    select * into strict post from public.discover_feed(1);
    if post.id <> show_id or not post.is_artist or post.created_at <> stamp
       or post.owner is not null or post.average is not null
       or post.event->>'tour_name' is distinct from 'Tour' or jsonb_array_length(post.photos) <> 2 then
      raise exception 'Discover artist summary, photo or rating threshold failed';
    end if;
    select * into strict post from public.discover_feed(1, stamp, show_id, true);
    if post.is_artist or post.id <> show_id or post.note is not null or post.score <> 9
       or post.owner->>'id' is distinct from author::text or jsonb_array_length(post.photos) <> 1 then
      raise exception 'Discover tied community post missing or hidden note exposed';
    end if;
    select * into strict post from public.discover_feed(1, stamp, show_id, false);
    if post.is_artist or post.id <> other_log or post.note is distinct from 'great show' then
      raise exception 'Discover cursor repeated the artist or skipped the second author';
    end if;
    reset role;

    -- This photo passes the viewer's RLS but is not public and must stay off the artist card.
    insert into public.wristbands(id, user_id, event_id, score, visibility, created_at)
      values (own_log, viewer, show_id, 7, 'friends', stamp + interval '1 second');
    insert into public.wristband_photos(wristband_id, owner_id, path, position)
      values (own_log, viewer, viewer::text || '/' || own_log::text || '_1.jpg', 0);
    insert into public.blocks(blocker_id, blocked_id) values (viewer, other_author);
    set local role authenticated;
    select * into strict post from public.discover_feed(50) where is_artist and id = show_id;
    if post.average is distinct from 8 or jsonb_array_length(post.photos) <> 1
       or post.photos->0->>'wristband_id' is distinct from show_id::text
       or exists (select from public.discover_feed(50) where id in (own_log, other_log)) then
      raise exception 'Discover aggregate or photo visibility failed after block';
    end if;
    reset role;
    update public.wristbands set visibility = 'friends' where id = show_id;
    set local role authenticated;
    if exists (select from public.discover_feed(50) where event->>'id' = show_id::text) then
      raise exception 'Discover retained a show with no visible public wristband';
    end if;
    reset role;
    raise exception 'Discover probe done' using errcode = 'WBPRB';
  exception when sqlstate 'WBPRB' then null;
  end;
end
$$;

-- Private wristbands: owner only. Followers and strangers cannot read the row
-- or its photos. Private scores stay out of event_score. A private insert
-- does not notify followers.
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_follower uuid := gen_random_uuid();
  v_stranger uuid := gen_random_uuid();
  v_event uuid;
  v_wb uuid;
  v_count int;
  v_score_count int;
begin
  insert into auth.users (id, aud, role, email)
    values (v_owner, 'authenticated', 'authenticated', 'rls-probe-private-owner@example.invalid'),
           (v_follower, 'authenticated', 'authenticated', 'rls-probe-private-follower@example.invalid'),
           (v_stranger, 'authenticated', 'authenticated', 'rls-probe-private-stranger@example.invalid');
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe private', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-private')
  returning id into v_event;
  insert into public.follows (follower_id, followee_id) values (v_follower, v_owner);

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_event, 9, 'private')
  returning id into v_wb;
  select count(*) into v_count from public.wristbands where id = v_wb;
  if v_count <> 1 then
    reset role;
    raise exception 'private wristband: owner saw % rows (expected 1)', v_count;
  end if;
  reset role;

  insert into public.wristband_photos (wristband_id, owner_id, path, position)
    values (v_wb, v_owner, v_owner::text || '/' || v_wb::text || '_1.jpg', 0);

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_follower), true);
  select count(*) into v_count from public.wristbands where id = v_wb;
  if v_count <> 0 then
    reset role;
    raise exception 'private wristband: follower saw % rows (expected 0)', v_count;
  end if;
  select count(*) into v_count from public.wristband_photos where wristband_id = v_wb;
  if v_count <> 0 then
    reset role;
    raise exception 'private wristband: follower saw % photo rows (expected 0)', v_count;
  end if;
  select es.count into v_score_count from public.event_score(v_event) es;
  if v_score_count <> 0 then
    reset role;
    raise exception 'private wristband: event_score counted % private ratings (expected 0)', v_score_count;
  end if;
  reset role;

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_stranger), true);
  select count(*) into v_count from public.wristbands where id = v_wb;
  reset role;
  if v_count <> 0 then
    raise exception 'private wristband: stranger saw % rows (expected 0)', v_count;
  end if;

  select count(*) into v_count from public.notifications
    where actor_id = v_owner and wristband_id = v_wb;
  if v_count <> 0 then
    raise exception 'private wristband: followers got % notifications (expected 0)', v_count;
  end if;

  delete from public.wristbands where id = v_wb;
  delete from public.follows where follower_id = v_follower;
  delete from public.events where id = v_event;
  delete from public.profiles where id in (v_owner, v_follower, v_stranger);
  delete from auth.users where id in (v_owner, v_follower, v_stranger);
exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_owner, v_follower, v_stranger);
  delete from public.follows where follower_id = v_follower;
  delete from public.events where id = v_event;
  delete from public.profiles where id in (v_owner, v_follower, v_stranger);
  delete from auth.users where id in (v_owner, v_follower, v_stranger);
  raise;
end
$$;

-- Unrated logs store NULL. A rating outside 0..10 is still rejected.
-- Likes and replies follow wristband visibility: a stranger cannot like or
-- reply to a private log, and the owner can.
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_stranger uuid := gen_random_uuid();
  v_event uuid;
  v_private_event uuid;
  v_public uuid;
  v_private uuid;
  v_count int;
  v_blocked boolean := false;
begin
  insert into auth.users (id, aud, role, email)
    values (v_owner, 'authenticated', 'authenticated', 'rls-probe-social-owner@example.invalid'),
           (v_stranger, 'authenticated', 'authenticated', 'rls-probe-social-stranger@example.invalid');
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe social', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-social')
  returning id into v_event;
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe social private', 'Probe Venue', '2026-01-02 00:00:00+00', 'rls-probe', 'probe-event-social-private')
  returning id into v_private_event;

  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_event, null, 'everyone')
  returning id into v_public;
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_private_event, 8, 'private')
  returning id into v_private;

  begin
    insert into public.wristbands (user_id, event_id, score, visibility)
      values (v_stranger, v_event, 11, 'everyone');
  exception when check_violation then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'wristbands: score 11 was accepted';
  end if;

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_stranger), true);
  insert into public.wristband_likes (user_id, wristband_id) values (v_stranger, v_public);
  insert into public.wristband_replies (wristband_id, user_id, body)
    values (v_public, v_stranger, 'great night');
  v_blocked := false;
  begin
    insert into public.wristband_likes (user_id, wristband_id) values (v_stranger, v_private);
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    reset role;
    raise exception 'private wristband: stranger liked a hidden log';
  end if;
  reset role;

  select count(*) into v_count from public.wristband_replies where wristband_id = v_public;
  if v_count <> 1 then
    raise exception 'public wristband: expected 1 reply, got %', v_count;
  end if;

  delete from public.wristbands where event_id in (v_event, v_private_event);
  delete from public.events where id in (v_event, v_private_event);
  delete from public.profiles where id in (v_owner, v_stranger);
  delete from auth.users where id in (v_owner, v_stranger);
exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_owner, v_stranger);
  delete from public.events where source_id in ('probe-event-social', 'probe-event-social-private');
  delete from public.profiles where id in (v_owner, v_stranger);
  delete from auth.users where id in (v_owner, v_stranger);
  raise;
end
$$;

-- Who you went with is readable by the wristband's owner only, and only people you follow can be
-- added. The owner can settle a tie; nobody else can.
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_friend uuid := gen_random_uuid();
  v_stranger uuid := gen_random_uuid();
  v_event uuid;
  v_band uuid;
  v_count int;
  v_blocked boolean := false;
begin
  insert into auth.users (id, aud, role, email)
    values (v_owner, 'authenticated', 'authenticated', 'rls-probe-with-owner@example.invalid'),
           (v_friend, 'authenticated', 'authenticated', 'rls-probe-with-friend@example.invalid'),
           (v_stranger, 'authenticated', 'authenticated', 'rls-probe-with-stranger@example.invalid');
  insert into public.follows (follower_id, followee_id) values (v_owner, v_friend), (v_friend, v_owner);
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe with', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-with')
  returning id into v_event;
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_event, 9, 'everyone')
  returning id into v_band;

  set local role authenticated;
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  insert into public.wristband_companions (wristband_id, companion_id) values (v_band, v_friend);
  update public.wristbands set tie_order = 12.5 where id = v_band;
  get diagnostics v_count = row_count;
  if v_count <> 1 then
    raise exception 'tie_order: owner could not settle a tie';
  end if;
  begin
    insert into public.wristband_companions (wristband_id, companion_id) values (v_band, v_stranger);
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'companions: owner added someone they do not follow';
  end if;

  -- The friend can see the wristband, but not who is named on it, and cannot change either.
  perform set_config('request.jwt.claims',
    format('{"sub":"%s","role":"authenticated"}', v_friend), true);
  select count(*) into v_count from public.wristband_companions;
  if v_count <> 0 then
    raise exception 'companions: visible to someone other than the owner';
  end if;
  update public.wristbands set tie_order = 1 where id = v_band;
  get diagnostics v_count = row_count;
  if v_count <> 0 then
    raise exception 'tie_order: another user settled a tie';
  end if;
  v_blocked := false;
  begin
    insert into public.wristband_companions (wristband_id, companion_id) values (v_band, v_owner);
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'companions: another user wrote to a wristband they do not own';
  end if;
  reset role;

  delete from public.wristbands where event_id = v_event;
  delete from public.events where id = v_event;
  delete from public.profiles where id in (v_owner, v_friend, v_stranger);
  delete from auth.users where id in (v_owner, v_friend, v_stranger);
exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_owner, v_friend, v_stranger);
  delete from public.events where source_id = 'probe-event-with';
  delete from public.profiles where id in (v_owner, v_friend, v_stranger);
  delete from auth.users where id in (v_owner, v_friend, v_stranger);
  raise;
end
$$;

-- add_show: people can add a past show, get the existing one when there is one, and nothing else.
do $$
declare
  v_user  uuid := gen_random_uuid();
  v_known uuid;
  v_first public.events;
  v_again public.events;
  v_case  record;
begin
  insert into auth.users (id, aud, role, email)
    values (v_user, 'authenticated', 'authenticated', 'rls-probe-add-show@example.invalid');
  insert into public.events (name, venue_name, venue_city, starts_at, local_date, source, source_id)
    values ('Add Show Known', 'Probe Hall', 'Probeville', '2001-05-05 03:00:00+00', '2001-05-04', 'rls-probe', 'probe-add-show')
    returning id into v_known;

  if has_function_privilege('anon', 'public.add_show(text, text, text, date)', 'execute') then
    raise exception 'add_show: signed-out callers can add shows';
  end if;

  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_user), true);

  select * into v_first from public.add_show('add show known', 'A Different Name', 'PROBEVILLE', '2001-05-04');
  if v_first.id <> v_known then raise exception 'add_show: duplicated a show we already have'; end if;

  select * into v_first from public.add_show('  Add Show   New ', 'Probe Hall', 'Probeville', '1991-01-20');
  if v_first.name <> 'Add Show New' or v_first.source <> 'user' or v_first.local_date <> '1991-01-20'
     or v_first.artist_name is not null then
    raise exception 'add_show: stored the wrong show: %', v_first;
  end if;
  if (v_first.starts_at at time zone 'Pacific/Auckland')::date <> '1991-01-20'
     or (v_first.starts_at at time zone 'Pacific/Honolulu')::date <> '1991-01-20' then
    raise exception 'add_show: the day changes with the phone''s time zone';
  end if;
  perform public.add_show(rpad('Add Show Long', 100, 'x'), repeat('v', 200), repeat('c', 120), '1991-01-20');
  select * into v_again from public.add_show('add show new', 'probe hall', 'Probeville', '1991-01-20');
  if v_again.id <> v_first.id then raise exception 'add_show: added the same show twice'; end if;
  select * into v_again from public.add_show('Add Show New', 'Probe Hall', 'Probeville', '1991-01-21');
  if v_again.id = v_first.id then raise exception 'add_show: merged two different nights'; end if;

  for v_case in
    select * from (values
      ('Add Show New', 'Probe Hall', 'Probeville', current_date + 5, '22023'),
      ('Add Show New', 'Probe Hall', 'Probeville', null::date,       '22023'),
      ('   ',          'Probe Hall', 'Probeville', date '1991-01-20', '22023'),
      ('Add Show New', null,         'Probeville', date '1991-01-20', '22023'),
      ('Add Show New', 'kkk',        'Probeville', date '1991-01-20', '23514')
    ) c(name, venue, city, day, code)
  loop
    begin
      perform public.add_show(v_case.name, v_case.venue, v_case.city, v_case.day);
      raise exception 'add_show: accepted a bad show' using errcode = 'P0001';
    exception when others then
      if sqlstate <> v_case.code then
        raise exception 'add_show: expected % for %, got % (%)', v_case.code, v_case, sqlstate, sqlerrm;
      end if;
    end;
  end loop;

  -- Direct writes stay closed.
  begin
    insert into public.events (name, venue_name, starts_at, source, source_id)
      values ('Add Show Direct', 'Probe Hall', now(), 'user', 'probe-add-show-direct');
    raise exception 'add_show: a client wrote to events directly' using errcode = 'P0001';
  exception when insufficient_privilege then null;
  end;

  reset role;
  insert into public.event_requests (user_id, status) select v_user, 'added' from generate_series(1, 50);
  set local role authenticated;
  begin
    perform public.add_show('Add Show Limit', 'Probe Hall', 'Probeville', '1991-01-20');
    raise exception 'add_show: no daily limit' using errcode = 'P0001';
  exception when sqlstate '53400' then null;
  end;
  reset role;

  delete from public.events where source = 'user' and name like 'Add Show %';
  delete from public.events where id = v_known;
  delete from public.profiles where id = v_user;
  delete from auth.users where id = v_user;
end
$$;

-- Launch audit (20261228160000): replies are filtered, reportable and limited, created_at can't be
-- forged, and the feed's counts match what the viewer may see.
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_author uuid := gen_random_uuid();
  v_event uuid;
  v_band uuid;
  v_reply uuid;
  v_row record;
  v_count int;
  v_blocked boolean := false;
begin
  insert into auth.users (id, aud, role, email)
    values (v_owner, 'authenticated', 'authenticated', 'rls-probe-launch-owner@example.invalid'),
           (v_author, 'authenticated', 'authenticated', 'rls-probe-launch-author@example.invalid');
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe launch', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-launch')
  returning id into v_event;

  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  begin
    insert into public.wristbands (user_id, event_id, score, visibility, created_at)
      values (v_owner, v_event, 9, 'everyone', '2099-01-01');
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'wristbands: a client chose created_at';
  end if;
  insert into public.wristbands (user_id, event_id, score, note, visibility)
    values (v_owner, v_event, 9, 'n', 'everyone') returning id into v_band;
  if has_column_privilege('public.wristband_likes', 'created_at', 'INSERT')
     or has_column_privilege('public.wristband_replies', 'created_at', 'INSERT')
     or has_column_privilege('public.follows', 'created_at', 'INSERT')
     or has_column_privilege('public.event_requests', 'created_at', 'INSERT') then
    raise exception 'rate limits: a client can backdate created_at';
  end if;

  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_author), true);
  insert into public.wristband_likes (user_id, wristband_id) values (v_author, v_band);
  insert into public.wristband_replies (wristband_id, user_id, body) values (v_band, v_author, 'great night');
  insert into public.wristband_replies (wristband_id, user_id, body) values (v_band, v_author, 'you nazi');
  select * into strict v_row from public.wristband_social_counts(array[v_band, v_band]);
  if v_row.like_count <> 1 or v_row.reply_count <> 2 or not v_row.liked then
    raise exception 'social counts: wrong for the author: %', v_row;
  end if;

  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  if exists (select 1 from public.wristband_replies where body = 'you nazi') then
    raise exception 'replies: a hidden reply reached someone else';
  end if;
  select id into strict v_reply from public.wristband_replies where body = 'great night';
  select * into strict v_row from public.wristband_social_counts(array[v_band]);
  if v_row.liked or v_row.reply_count <> (select count(*) from public.wristband_replies where wristband_id = v_band) then
    raise exception 'social counts: disagree with what the viewer can read: %', v_row;
  end if;
  insert into public.reports (reporter_id, reported_user_id, reply_id, reason) values (v_owner, v_author, v_reply, 'spam');

  -- 2 replies so far; the 31st in ten minutes is refused.
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_author), true);
  for i in 3..30 loop
    insert into public.wristband_replies (wristband_id, user_id, body) values (v_band, v_author, 'r' || i);
  end loop;
  v_blocked := false;
  begin
    insert into public.wristband_replies (wristband_id, user_id, body) values (v_band, v_author, 'one too many');
  exception when sqlstate '53400' then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'replies: no burst limit';
  end if;

  -- Deleting a reply keeps the report about it.
  delete from public.wristband_replies where id = v_reply;
  reset role;
  select count(*) into v_count from public.reports where reported_user_id = v_author and reply_id is null;
  if v_count <> 1 then
    raise exception 'reports: lost with the reply';
  end if;

  v_blocked := false;
  begin
    update public.wristbands set note = repeat('x', 2001) where id = v_band;
  exception when check_violation then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'wristbands: a 2,001 character note was accepted';
  end if;

  delete from public.wristbands where event_id = v_event;
  delete from public.events where id = v_event;
  delete from public.profiles where id in (v_owner, v_author);
  delete from auth.users where id in (v_owner, v_author);
exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_owner, v_author);
  delete from public.events where source_id = 'probe-event-launch';
  delete from public.profiles where id in (v_owner, v_author);
  delete from auth.users where id in (v_owner, v_author);
  raise;
end
$$;

-- Went-with invites (20270101130000): the person named is told, shows as accepted only once they say
-- so or collect the show, and learns nothing about a private wristband.
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_friend uuid := gen_random_uuid();
  v_other uuid := gen_random_uuid();
  v_event uuid;
  v_event2 uuid;
  v_band uuid;
  v_band2 uuid;
  v_count int;
  v_row record;
  v_blocked boolean := false;
begin
  insert into auth.users (id, aud, role, email)
    values (v_owner, 'authenticated', 'authenticated', 'rls-probe-invite-owner@example.invalid'),
           (v_friend, 'authenticated', 'authenticated', 'rls-probe-invite-friend@example.invalid'),
           (v_other, 'authenticated', 'authenticated', 'rls-probe-invite-other@example.invalid');
  -- The friend doesn't follow back, so a friends-only wristband stays unreadable to them.
  insert into public.follows (follower_id, followee_id) values (v_owner, v_friend), (v_owner, v_other);
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe invite', 'Probe Venue', '2026-01-01 00:00:00+00', 'rls-probe', 'probe-event-invite')
  returning id into v_event;
  insert into public.events (name, venue_name, starts_at, source, source_id)
    values ('RLS Probe invite 2', 'Probe Venue', '2026-01-02 00:00:00+00', 'rls-probe', 'probe-event-invite-2')
  returning id into v_event2;
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_event, 9, 'friends') returning id into v_band;
  insert into public.wristbands (user_id, event_id, score, visibility)
    values (v_owner, v_event2, 9, 'private') returning id into v_band2;

  set local role authenticated;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  begin
    insert into public.wristband_companions (wristband_id, companion_id, accepted_at) values (v_band, v_friend, now());
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'invites: the owner accepted for someone else';
  end if;
  insert into public.wristband_companions (wristband_id, companion_id)
    values (v_band, v_friend), (v_band, v_other), (v_band2, v_friend);
  select count(*) into v_count from public.wristband_companions where accepted_at is not null;
  if v_count <> 0 then
    raise exception 'invites: accepted before anyone answered';
  end if;

  -- The friend sees one invite, not the private one, and not the wristband.
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_friend), true);
  select count(*) into v_count from public.notifications where kind = 'show_invite';
  if v_count <> 1 then
    raise exception 'invites: friend sees % invites (expected 1)', v_count;
  end if;
  if exists (select 1 from public.wristbands where id = v_band) then
    raise exception 'invites: an invite opened a friends-only wristband';
  end if;
  select * into strict v_row from public.show_invites();
  if v_row.wristband_id <> v_band or v_row.event_id <> v_event or v_row.accepted or v_row.collected then
    raise exception 'invites: wrong invite: %', v_row;
  end if;
  v_blocked := false;
  begin
    perform public.answer_show_invite(v_band2, true);
  exception when sqlstate 'P0002' then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'invites: answered an invite to a private wristband';
  end if;
  perform public.answer_show_invite(v_band, true);

  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  select count(*) into v_count from public.wristband_companions
    where companion_id = v_friend and wristband_id = v_band and accepted_at is not null;
  if v_count <> 1 then
    raise exception 'invites: accepting did not reach the owner';
  end if;
  -- Making the private wristband visible sends the invite it held back.
  update public.wristbands set visibility = 'everyone' where id = v_band2;

  -- A private wristband answers nothing. Making it visible does.
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_friend), true);
  select count(*) into v_count from public.show_invites();
  if v_count <> 2 then
    raise exception 'invites: friend has % invites after the wristband was shown (expected 2)', v_count;
  end if;
  insert into public.wristbands (user_id, event_id, score, visibility) values (v_friend, v_event2, 7, 'private');
  select * into strict v_row from public.show_invites() i where i.wristband_id = v_band2;
  if v_row.accepted or not v_row.collected then
    raise exception 'invites: a private wristband answered: %', v_row;
  end if;
  update public.wristbands set visibility = 'friends' where user_id = v_friend and event_id = v_event2;
  select * into strict v_row from public.show_invites() i where i.wristband_id = v_band2;
  if not v_row.accepted then
    raise exception 'invites: collecting the show did not accept';
  end if;

  -- No takes them off and hides the invite. Being added again does not notify twice.
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_other), true);
  perform public.answer_show_invite(v_band, false);
  if exists (select 1 from public.notifications where kind = 'show_invite') then
    raise exception 'invites: a declined invite still shows';
  end if;
  perform set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', v_owner), true);
  if exists (select 1 from public.wristband_companions where companion_id = v_other) then
    raise exception 'invites: declining left them on the wristband';
  end if;
  insert into public.wristband_companions (wristband_id, companion_id) values (v_band, v_other);
  -- Someone who already has the show is accepted straight away.
  delete from public.wristband_companions where wristband_id = v_band2;
  insert into public.wristband_companions (wristband_id, companion_id) values (v_band2, v_friend);
  select count(*) into v_count from public.wristband_companions where wristband_id = v_band2 and accepted_at is not null;
  if v_count <> 1 then
    raise exception 'invites: someone who collected the show was not accepted';
  end if;
  reset role;
  select count(*) into v_count from public.notifications where user_id = v_other and kind = 'show_invite';
  if v_count <> 1 then
    raise exception 'invites: notified % times (expected 1)', v_count;
  end if;

  -- Invites already sent count toward the hourly limit after the people are taken off.
  insert into auth.users (id, aud, role, email)
    select gen_random_uuid(), 'authenticated', 'authenticated', 'rls-probe-invite-many-' || i || '@example.invalid'
    from generate_series(1, 100) i;
  insert into public.notifications (user_id, actor_id, kind, wristband_id)
    select id, v_owner, 'show_invite', v_band from auth.users where email like 'rls-probe-invite-many-%';
  delete from public.wristband_companions where companion_id = v_other;
  set local role authenticated;
  v_blocked := false;
  begin
    insert into public.wristband_companions (wristband_id, companion_id) values (v_band, v_other);
  exception when sqlstate '53400' then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'invites: removing people made room for more invites';
  end if;
  reset role;
  delete from public.profiles where id in (select id from auth.users where email like 'rls-probe-invite-many-%');
  delete from auth.users where email like 'rls-probe-invite-many-%';

  delete from public.wristbands where event_id in (v_event, v_event2);
  delete from public.events where id in (v_event, v_event2);
  delete from public.profiles where id in (v_owner, v_friend, v_other);
  delete from auth.users where id in (v_owner, v_friend, v_other);
exception when others then
  reset role;
  delete from public.wristbands where user_id in (v_owner, v_friend, v_other);
  delete from public.events where source_id in ('probe-event-invite', 'probe-event-invite-2');
  delete from public.profiles where id in (select id from auth.users where email like 'rls-probe-invite-many-%');
  delete from auth.users where email like 'rls-probe-invite-many-%';
  delete from public.profiles where id in (v_owner, v_friend, v_other);
  delete from auth.users where id in (v_owner, v_friend, v_other);
  raise;
end
$$;
