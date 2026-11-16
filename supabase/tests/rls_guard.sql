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
